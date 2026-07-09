/**
 * @description Unit tests for the EMICalculator utility.
 * @author      LOS Team
 */
@IsTest
private class EMICalculatorTest {

    @IsTest
    static void calculateEMI_standardLoan() {
        // 10L @ 10% for 120 months ~ 13,215
        Decimal emi = EMICalculator.calculateEMI(1000000, 10.0, 120);
        System.assert(emi > 13000 && emi < 13300, 'Unexpected EMI: ' + emi);
    }

    @IsTest
    static void calculateEMI_zeroInterest() {
        Decimal emi = EMICalculator.calculateEMI(120000, 0, 12);
        System.assertEquals(10000.00, emi, 'Zero-interest EMI should be principal / tenure');
    }

    @IsTest
    static void calculateEMI_invalidInputs() {
        System.assertEquals(0, EMICalculator.calculateEMI(0, 10, 60), 'Zero principal -> 0');
        System.assertEquals(0, EMICalculator.calculateEMI(100000, 10, 0), 'Zero tenure -> 0');
        System.assertEquals(0, EMICalculator.calculateEMI(null, 10, 60), 'Null principal -> 0');
    }

    @IsTest
    static void reversePrincipal_roundTrip() {
        Decimal principal = EMICalculator.reversePrincipal(13215, 10.0, 120);
        System.assert(principal > 990000 && principal < 1010000, 'Unexpected principal: ' + principal);
    }

    @IsTest
    static void reversePrincipal_zeroInterest() {
        System.assertEquals(120000.00, EMICalculator.reversePrincipal(10000, 0, 12), 'Zero-rate reverse');
    }

    @IsTest
    static void reversePrincipal_invalid() {
        System.assertEquals(0, EMICalculator.reversePrincipal(0, 10, 60), 'Zero EMI -> 0');
        System.assertEquals(0, EMICalculator.reversePrincipal(null, 10, 60), 'Null EMI -> 0');
    }

    @IsTest
    static void interestAndPayable() {
        Decimal interest = EMICalculator.totalInterest(1000000, 10.0, 120);
        Decimal payable = EMICalculator.totalPayable(1000000, 10.0, 120);
        System.assert(interest > 0, 'Interest should be positive');
        System.assertEquals(payable, (interest + 1000000).setScale(2), 'Payable = principal + interest');
        System.assertEquals(0, EMICalculator.totalInterest(null, 10, 60), 'Null principal -> 0 interest');
        System.assertEquals(0, EMICalculator.totalPayable(null, 10, 60), 'Null principal -> 0 payable');
    }
}
