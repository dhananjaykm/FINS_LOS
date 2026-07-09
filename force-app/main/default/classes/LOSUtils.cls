/**
 * @description Cross-cutting, reusable helpers for the Loan Origination System:
 *              record-type resolution, CSV parsing, age math, and category mapping.
 *              Stateless and composable; holds no business rules of its own.
 * @author      LOS Team
 */
public inherited sharing class LOSUtils {

    private LOSUtils() {}

    // Cache record type ids per object+developerName for the transaction
    private static Map<String, Id> recordTypeIdCache = new Map<String, Id>();

    /**
     * @description Resolves a record type Id by developer name for any SObject type.
     * @param sobjectType   The SObjectType (e.g. Loan_Application__c.SObjectType)
     * @param developerName The record type developer name
     * @return Record type Id, or null if not found
     */
    public static Id recordTypeId(Schema.SObjectType sobjectType, String developerName) {
        if (sobjectType == null || String.isBlank(developerName)) {
            return null;
        }
        String key = sobjectType.getDescribe().getName() + '.' + developerName;
        if (!recordTypeIdCache.containsKey(key)) {
            Schema.RecordTypeInfo info = sobjectType.getDescribe()
                .getRecordTypeInfosByDeveloperName().get(developerName);
            recordTypeIdCache.put(key, info == null ? null : info.getRecordTypeId());
        }
        return recordTypeIdCache.get(key);
    }

    /**
     * @description Resolves the Loan_Application__c record type for a major category.
     */
    public static Id loanApplicationRecordTypeId(String majorCategory) {
        String devName = LOSConstants.RECORD_TYPE_BY_CATEGORY.get(majorCategory);
        if (String.isBlank(devName)) {
            devName = LOSConstants.RT_PERSONAL;
        }
        return recordTypeId(Loan_Application__c.SObjectType, devName);
    }

    /**
     * @description Splits a comma-separated string into a trimmed, non-blank list.
     */
    public static List<String> splitCsv(String value) {
        List<String> result = new List<String>();
        if (String.isBlank(value)) {
            return result;
        }
        for (String part : value.split(',')) {
            String trimmed = part == null ? '' : part.trim();
            if (String.isNotBlank(trimmed)) {
                result.add(trimmed);
            }
        }
        return result;
    }

    /**
     * @description Computes age in whole years from a date of birth.
     */
    public static Integer ageInYears(Date dob) {
        if (dob == null) {
            return null;
        }
        Integer age = dob.daysBetween(Date.today()) / 365;
        return age < 0 ? 0 : age;
    }

    /**
     * @description Null-safe annual-from-monthly income derivation.
     */
    public static Decimal annualFromMonthly(Decimal monthly) {
        return monthly == null ? null : monthly * 12;
    }

    /**
     * @description Returns the first non-null value (Decimal coalesce).
     */
    public static Decimal coalesce(Decimal primary, Decimal fallback) {
        return primary != null ? primary : fallback;
    }

    private static Map<String, Id> queueIdCache = new Map<String, Id>();

    /**
     * @description Resolves a Queue (Group) Id by its developer name, cached per
     *              transaction. Returns null when the queue is not found.
     */
    public static Id queueId(String developerName) {
        if (String.isBlank(developerName)) {
            return null;
        }
        if (!queueIdCache.containsKey(developerName)) {
            List<Group> queues = [
                SELECT Id FROM Group
                WHERE Type = 'Queue' AND DeveloperName = :developerName
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            queueIdCache.put(developerName, queues.isEmpty() ? null : queues[0].Id);
        }
        return queueIdCache.get(developerName);
    }
}
