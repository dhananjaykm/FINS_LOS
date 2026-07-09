/**
 * @description Stateless, reusable loan amortisation math. Kept free of SObjects
 *              and DML so it can be composed from triggers, services, engines, and
 *              invocable contexts alike.
 * @author      LOS Team
 */
public inherited sharing class EMICalculator {

    private EMICalculator() {}

    /**
     * @description Equated Monthly Instalment.
     *              EMI = P * r * (1+r)^n / ((1+r)^n - 1)
     * @param principal      Loan principal
     * @param annualRatePct  Annual interest rate as a percentage (e.g. 10.5)
     * @param tenureMonths   Tenure in months
     * @return Monthly instalment rounded to 2 decimals, or 0 for invalid inputs
     */
    public static Decimal calculateEMI(Decimal principal, Decimal annualRatePct, Decimal tenureMonths) {
        if (principal == null || tenureMonths == null || principal == 0 || tenureMonths == 0) {
            return 0;
        }
        Decimal r = (annualRatePct == null ? 0 : annualRatePct / 100) / 12;
        if (r == 0) {
            return (principal / tenureMonths).setScale(2);
        }
        Double rD = r.doubleValue();
        Double pow = Math.pow(1 + rD, tenureMonths.doubleValue());
        return Decimal.valueOf(principal.doubleValue() * rD * pow / (pow - 1)).setScale(2);
    }

    /**
     * @description Reverse EMI – maximum principal affordable for a given EMI.
     * @param maxEMI         Maximum monthly instalment the borrower can afford
     * @param annualRatePct  Annual interest rate as a percentage
     * @param tenureMonths   Tenure in months
     * @return Principal rounded to 2 decimals
     */
    public static Decimal reversePrincipal(Decimal maxEMI, Decimal annualRatePct, Decimal tenureMonths) {
        if (maxEMI == null || tenureMonths == null || maxEMI <= 0 || tenureMonths == 0) {
            return 0;
        }
        Decimal r = (annualRatePct == null ? 0 : annualRatePct / 100) / 12;
        if (r == 0) {
            return (maxEMI * tenureMonths).setScale(2);
        }
        Double rD = r.doubleValue();
        Double pow = Math.pow(1 + rD, tenureMonths.doubleValue());
        return Decimal.valueOf(maxEMI.doubleValue() * (pow - 1) / (rD * pow)).setScale(2);
    }

    /**
     * @description Total interest payable over the life of the loan.
     */
    public static Decimal totalInterest(Decimal principal, Decimal annualRatePct, Decimal tenureMonths) {
        if (principal == null || tenureMonths == null) {
            return 0;
        }
        Decimal emi = calculateEMI(principal, annualRatePct, tenureMonths);
        return (emi * tenureMonths - principal).setScale(2);
    }

    /**
     * @description Total amount payable (principal + interest).
     */
    public static Decimal totalPayable(Decimal principal, Decimal annualRatePct, Decimal tenureMonths) {
        if (principal == null || tenureMonths == null) {
            return 0;
        }
        return (calculateEMI(principal, annualRatePct, tenureMonths) * tenureMonths).setScale(2);
    }
}
