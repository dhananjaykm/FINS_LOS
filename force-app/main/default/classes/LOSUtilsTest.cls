/**
 * @description Unit tests for the LOSUtils helper utility.
 * @author      LOS Team
 */
@IsTest
private class LOSUtilsTest {

    @IsTest
    static void splitCsv_trimsAndDropsBlanks() {
        List<String> parts = LOSUtils.splitCsv(' a , b ,, c ');
        System.assertEquals(new List<String>{'a', 'b', 'c'}, parts, 'Should trim and drop blanks');
        System.assertEquals(0, LOSUtils.splitCsv(null).size(), 'Null -> empty');
        System.assertEquals(0, LOSUtils.splitCsv('   ').size(), 'Blank -> empty');
    }

    @IsTest
    static void ageInYears_computesAndGuards() {
        System.assertEquals(30, LOSUtils.ageInYears(Date.today().addYears(-30)), 'Age should be 30');
        System.assertEquals(null, LOSUtils.ageInYears(null), 'Null DOB -> null');
        System.assertEquals(0, LOSUtils.ageInYears(Date.today().addYears(5)), 'Future DOB clamps to 0');
    }

    @IsTest
    static void annualFromMonthly_andCoalesce() {
        System.assertEquals(600000, LOSUtils.annualFromMonthly(50000), '12x monthly');
        System.assertEquals(null, LOSUtils.annualFromMonthly(null), 'Null -> null');
        System.assertEquals(5, LOSUtils.coalesce(5, 9), 'Primary wins');
        System.assertEquals(9, LOSUtils.coalesce(null, 9), 'Fallback when null');
    }

    @IsTest
    static void recordTypeId_resolvesAndCaches() {
        Id rt = LOSUtils.loanApplicationRecordTypeId(LOSConstants.CAT_HOME);
        // Second call exercises the cache branch
        Id rtCached = LOSUtils.loanApplicationRecordTypeId(LOSConstants.CAT_HOME);
        System.assertEquals(rt, rtCached, 'Cached value should match');
        System.assertEquals(null, LOSUtils.recordTypeId(null, 'X'), 'Null type -> null');
        System.assertEquals(null, LOSUtils.recordTypeId(Loan_Application__c.SObjectType, ''), 'Blank name -> null');
        // Unknown category falls back to Personal_Loan dev name (may be null if RT absent, but should not throw)
        LOSUtils.loanApplicationRecordTypeId('Nonexistent Category');
    }
}
