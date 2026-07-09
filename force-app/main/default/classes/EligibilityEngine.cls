/**
 * @description Rules-based eligibility engine for the Loan Origination System.
 *              Evaluates applicant and application data against product rules
 *              without hardcoded product logic — every rule is data-driven via
 *              the Product_Rules__c configuration object.
 * @author      LOS Team
 */
public with sharing class EligibilityEngine {

    /** Wrapper for eligibility evaluation result */
    public class EligibilityResult {
        @AuraEnabled public Boolean eligible { get; set; }
        @AuraEnabled public Decimal eligibleAmount { get; set; }
        @AuraEnabled public List<String> failureReasons { get; set; }
        @AuraEnabled public List<String> passedChecks { get; set; }
        @AuraEnabled public String status { get; set; }

        public EligibilityResult() {
            this.eligible = true;
            this.failureReasons = new List<String>();
            this.passedChecks = new List<String>();
        }
    }

    private LoanProductSelector productSelector;

    public EligibilityEngine() {
        this.productSelector = new LoanProductSelector();
    }

    @TestVisible
    private EligibilityEngine(LoanProductSelector selectorOverride) {
        this.productSelector = selectorOverride;
    }

    /**
     * @description Main evaluation entry point.
     * @param application  The loan application record (must have Loan_Product__c, Primary_Applicant__c populated)
     * @param applicant    The primary applicant record with income, age, credit score fields
     * @return EligibilityResult containing eligible flag, amount, and reasons
     */
    public EligibilityResult evaluate(Loan_Application__c application, LOS_Applicant__c applicant) {
        EligibilityResult result = new EligibilityResult();

        Loan_Product_Master__c product = productSelector.selectByIdWithRules(application.Loan_Product__c);

        if (product == null) {
            result.eligible = false;
            result.failureReasons.add('Loan product not found or inactive.');
            result.status = LOSConstants.ELIG_NOT_ELIGIBLE;
            return result;
        }

        if (product.Product_Rules__r == null || product.Product_Rules__r.isEmpty()) {
            result.eligible = true;
            result.eligibleAmount = application.Requested_Amount__c;
            result.status = LOSConstants.ELIG_ELIGIBLE;
            result.passedChecks.add('No restrictive rules configured – application passes by default.');
            return result;
        }

        Product_Rules__c rules = product.Product_Rules__r[0];

        evaluateAge(applicant, rules, result);
        evaluateIncome(applicant, rules, result, product);
        evaluateCreditScore(applicant, rules, result);
        evaluateFOIR(applicant, application, rules, result);
        evaluateAmountBounds(application, product, result);

        if (product.Security_Type__c == LOSConstants.SECURITY_SECURED) {
            evaluateLTV(application, rules, result);
        }

        if (product.Workflow_Type__c == LOSConstants.WF_GOLD) {
            evaluateGoldPurity(application, rules, result);
        }

        if (rules.Requires_Land_Ownership__c == true) {
            evaluateLandOwnership(applicant, result);
        }

        result.eligible = result.failureReasons.isEmpty();
        result.eligibleAmount = result.eligible
            ? calculateEligibleAmount(applicant, application, product, rules)
            : 0;
        result.status = result.eligible ? LOSConstants.ELIG_ELIGIBLE : LOSConstants.ELIG_NOT_ELIGIBLE;

        return result;
    }

    // --- Private evaluation methods ---

    private void evaluateAge(LOS_Applicant__c applicant, Product_Rules__c rules, EligibilityResult result) {
        if (applicant.Date_of_Birth__c == null) {
            result.failureReasons.add('Date of Birth is required for age verification.');
            return;
        }
        Integer age = LOSUtils.ageInYears(applicant.Date_of_Birth__c);

        if (rules.Minimum_Age__c != null && age < (Integer) rules.Minimum_Age__c) {
            result.failureReasons.add(
                'Applicant age ' + age + ' is below the minimum required age of ' + (Integer) rules.Minimum_Age__c + ' years.'
            );
        } else if (rules.Minimum_Age__c != null) {
            result.passedChecks.add('Age check passed: ' + age + ' years.');
        }

        if (rules.Maximum_Age__c != null && age > (Integer) rules.Maximum_Age__c) {
            result.failureReasons.add(
                'Applicant age ' + age + ' exceeds the maximum allowed age of ' + (Integer) rules.Maximum_Age__c + ' years.'
            );
        }
    }

    private void evaluateIncome(
        LOS_Applicant__c applicant, Product_Rules__c rules,
        EligibilityResult result, Loan_Product_Master__c product
    ) {
        Decimal monthlyIncome = applicant.Monthly_Income__c ?? 0;
        if (rules.Minimum_Income__c != null && monthlyIncome < rules.Minimum_Income__c) {
            result.failureReasons.add(
                'Monthly income ₹' + monthlyIncome.setScale(0) +
                ' is below the required minimum of ₹' + rules.Minimum_Income__c.setScale(0) + '.'
            );
        } else if (rules.Minimum_Income__c != null) {
            result.passedChecks.add('Income check passed: ₹' + monthlyIncome.setScale(0) + '/month.');
        }
    }

    private void evaluateCreditScore(LOS_Applicant__c applicant, Product_Rules__c rules, EligibilityResult result) {
        if (rules.Bureau_Score_Cutoff__c == null) {
            return;
        }
        Integer score = (Integer)(applicant.Credit_Score__c ?? 0);
        if (score < (Integer) rules.Bureau_Score_Cutoff__c) {
            result.failureReasons.add(
                'Credit score ' + score + ' is below the minimum required score of ' +
                (Integer) rules.Bureau_Score_Cutoff__c + '.'
            );
        } else {
            result.passedChecks.add('Credit score check passed: ' + score + '.');
        }
    }

    private void evaluateFOIR(
        LOS_Applicant__c applicant, Loan_Application__c application,
        Product_Rules__c rules, EligibilityResult result
    ) {
        if (rules.Maximum_FOIR__c == null || applicant.Monthly_Income__c == null || applicant.Monthly_Income__c == 0) {
            return;
        }
        Decimal existingEMI = applicant.Existing_EMI__c ?? 0;
        Decimal proposedEMI = calculateEMI(
            application.Requested_Amount__c ?? 0,
            12.0,
            application.Requested_Tenure_Months__c != null ? (Decimal) application.Requested_Tenure_Months__c : 12
        );
        Decimal foir = ((existingEMI + proposedEMI) / applicant.Monthly_Income__c) * 100;

        if (foir > rules.Maximum_FOIR__c) {
            result.failureReasons.add(
                'FOIR ' + foir.setScale(1) + '% exceeds allowed maximum of ' +
                rules.Maximum_FOIR__c.setScale(1) + '%.'
            );
        } else {
            result.passedChecks.add('FOIR check passed: ' + foir.setScale(1) + '%.');
        }
    }

    private void evaluateAmountBounds(
        Loan_Application__c application, Loan_Product_Master__c product, EligibilityResult result
    ) {
        Decimal requested = application.Requested_Amount__c ?? 0;
        if (product.Min_Amount__c != null && requested < product.Min_Amount__c) {
            result.failureReasons.add(
                'Requested amount ₹' + requested.setScale(0) +
                ' is below the product minimum of ₹' + product.Min_Amount__c.setScale(0) + '.'
            );
        }
        if (product.Max_Amount__c != null && requested > product.Max_Amount__c) {
            result.failureReasons.add(
                'Requested amount ₹' + requested.setScale(0) +
                ' exceeds the product maximum of ₹' + product.Max_Amount__c.setScale(0) + '.'
            );
        }
        if (product.Min_Amount__c != null && product.Max_Amount__c != null &&
            requested >= product.Min_Amount__c && requested <= product.Max_Amount__c) {
            result.passedChecks.add('Loan amount is within product bounds.');
        }
    }

    private void evaluateLTV(Loan_Application__c application, Product_Rules__c rules, EligibilityResult result) {
        if (rules.Maximum_LTV__c == null) {
            return;
        }
        List<Collateral__c> collaterals = [
            SELECT Id, Market_Value__c, LTV_Percentage__c
            FROM Collateral__c
            WHERE Loan_Application__c = :application.Id
            WITH USER_MODE
        ];
        if (collaterals.isEmpty()) {
            result.failureReasons.add('No collateral found. This product requires collateral (secured loan).');
            return;
        }
        Decimal totalMarketValue = 0;
        for (Collateral__c col : collaterals) {
            totalMarketValue += col.Market_Value__c ?? 0;
        }
        Decimal ltvRatio = (application.Requested_Amount__c / totalMarketValue) * 100;
        if (ltvRatio > rules.Maximum_LTV__c) {
            result.failureReasons.add(
                'LTV ' + ltvRatio.setScale(1) + '% exceeds allowed maximum of ' +
                rules.Maximum_LTV__c.setScale(1) + '%.'
            );
        } else {
            result.passedChecks.add('LTV check passed: ' + ltvRatio.setScale(1) + '%.');
        }
    }

    private void evaluateGoldPurity(Loan_Application__c application, Product_Rules__c rules, EligibilityResult result) {
        if (rules.Gold_Purity_Min_Karats__c == null) {
            return;
        }
        List<Collateral__c> goldItems = [
            SELECT Id, Gold_Purity_Karats__c, Gold_Weight_Grams__c
            FROM Collateral__c
            WHERE Loan_Application__c = :application.Id
              AND Collateral_Type__c = 'Gold'
            WITH USER_MODE
        ];
        if (goldItems.isEmpty()) {
            result.failureReasons.add('Gold collateral is required for Gold Loan.');
            return;
        }
        for (Collateral__c gold : goldItems) {
            Decimal purity = gold.Gold_Purity_Karats__c ?? 0;
            if (purity < rules.Gold_Purity_Min_Karats__c) {
                result.failureReasons.add(
                    'Gold purity ' + purity + 'K is below the required minimum of ' +
                    rules.Gold_Purity_Min_Karats__c + 'K.'
                );
            } else {
                result.passedChecks.add('Gold purity check passed: ' + purity + 'K.');
            }
        }
    }

    private void evaluateLandOwnership(LOS_Applicant__c applicant, EligibilityResult result) {
        result.passedChecks.add('Land ownership verification required – to be confirmed during field visit.');
    }

    /**
     * @description Calculates the maximum eligible loan amount based on FOIR-adjusted income.
     */
    private Decimal calculateEligibleAmount(
        LOS_Applicant__c applicant, Loan_Application__c application,
        Loan_Product_Master__c product, Product_Rules__c rules
    ) {
        Decimal monthlyIncome = applicant.Monthly_Income__c ?? 0;
        Decimal existingEMI = applicant.Existing_EMI__c ?? 0;
        Decimal maxFoir = rules.Maximum_FOIR__c != null ? rules.Maximum_FOIR__c / 100 : 0.5;
        Decimal availableForEMI = (monthlyIncome * maxFoir) - existingEMI;

        if (availableForEMI <= 0) {
            return 0;
        }

        Decimal tenure = application.Requested_Tenure_Months__c != null
            ? (Decimal) application.Requested_Tenure_Months__c : 120;
        Decimal annualRate = product.Interest_Rate__c != null ? product.Interest_Rate__c : 10;
        Decimal eligibleAmount = reverseEMI(availableForEMI, annualRate, tenure);

        Decimal cap = product.Max_Amount__c ?? eligibleAmount;
        return Math.min(eligibleAmount, cap).setScale(2);
    }

    /**
     * @description Standard EMI. Delegates to the reusable EMICalculator utility;
     *              retained for backward compatibility with existing callers.
     */
    public static Decimal calculateEMI(Decimal principal, Decimal annualRatePct, Decimal tenureMonths) {
        return EMICalculator.calculateEMI(principal, annualRatePct, tenureMonths);
    }

    /**
     * @description Reverse EMI – given maximum EMI, calculate the principal.
     */
    private static Decimal reverseEMI(Decimal maxEMI, Decimal annualRatePct, Decimal tenureMonths) {
        return EMICalculator.reversePrincipal(maxEMI, annualRatePct, tenureMonths);
    }
}
