/**
 * @description Lightweight, reusable trigger framework. Each SObject trigger
 *              delegates to a single handler class that extends this base.
 *              Provides context routing, per-handler bypass, and recursion control.
 *
 *              Usage in a trigger:
 *                  trigger LoanApplicationTrigger on Loan_Application__c
 *                      (before insert, before update, after insert, after update) {
 *                      new LoanApplicationTriggerHandler().run();
 *                  }
 *
 *              Usage in a handler:
 *                  public class LoanApplicationTriggerHandler extends TriggerHandler {
 *                      protected override void beforeInsert() { ... }
 *                  }
 * @author      LOS Team
 */
public virtual class TriggerHandler {

    // Per-transaction recursion guard, keyed by handler + context
    private static Map<String, Integer> loopCountMap = new Map<String, Integer>();
    private static Set<String> bypassedHandlers = new Set<String>();

    @TestVisible
    private TriggerContext context;
    @TestVisible
    private Boolean isTriggerExecuting;

    private Integer maxLoopCount = -1;

    /** Trigger operation contexts. */
    @TestVisible
    private enum TriggerContext {
        BEFORE_INSERT, BEFORE_UPDATE, BEFORE_DELETE,
        AFTER_INSERT, AFTER_UPDATE, AFTER_DELETE, AFTER_UNDELETE
    }

    public TriggerHandler() {
        this.setContext();
    }

    /**
     * @description Main entry point. Routes to the appropriate context method,
     *              honouring bypass flags and recursion limits.
     */
    public void run() {
        if (!validateRun()) {
            return;
        }
        addToLoopCount();

        switch on this.context {
            when BEFORE_INSERT  { this.beforeInsert(); }
            when BEFORE_UPDATE  { this.beforeUpdate(); }
            when BEFORE_DELETE  { this.beforeDelete(); }
            when AFTER_INSERT   { this.afterInsert(); }
            when AFTER_UPDATE   { this.afterUpdate(); }
            when AFTER_DELETE   { this.afterDelete(); }
            when AFTER_UNDELETE { this.afterUndelete(); }
        }
    }

    /**
     * @description Sets the maximum number of times the handler may run within a
     *              single context to guard against unbounded recursion.
     */
    public void setMaxLoopCount(Integer max) {
        this.maxLoopCount = max;
    }

    public void clearMaxLoopCount() {
        this.maxLoopCount = -1;
    }

    // --- Bypass API (composable, e.g. during data migrations) ---

    public static void bypass(String handlerName) {
        bypassedHandlers.add(handlerName);
    }

    public static void clearBypass(String handlerName) {
        bypassedHandlers.remove(handlerName);
    }

    public static Boolean isBypassed(String handlerName) {
        return bypassedHandlers.contains(handlerName);
    }

    public static void clearAllBypasses() {
        bypassedHandlers.clear();
    }

    // --- Overridable context methods (no-op by default) ---

    @TestVisible protected virtual void beforeInsert() {}
    @TestVisible protected virtual void beforeUpdate() {}
    @TestVisible protected virtual void beforeDelete() {}
    @TestVisible protected virtual void afterInsert() {}
    @TestVisible protected virtual void afterUpdate() {}
    @TestVisible protected virtual void afterDelete() {}
    @TestVisible protected virtual void afterUndelete() {}

    // --- Internal plumbing ---

    private void setContext() {
        this.isTriggerExecuting = Trigger.isExecuting;
        if (!this.isTriggerExecuting) {
            return;
        }
        if (Trigger.isBefore && Trigger.isInsert)        { this.context = TriggerContext.BEFORE_INSERT; }
        else if (Trigger.isBefore && Trigger.isUpdate)   { this.context = TriggerContext.BEFORE_UPDATE; }
        else if (Trigger.isBefore && Trigger.isDelete)   { this.context = TriggerContext.BEFORE_DELETE; }
        else if (Trigger.isAfter && Trigger.isInsert)    { this.context = TriggerContext.AFTER_INSERT; }
        else if (Trigger.isAfter && Trigger.isUpdate)    { this.context = TriggerContext.AFTER_UPDATE; }
        else if (Trigger.isAfter && Trigger.isDelete)    { this.context = TriggerContext.AFTER_DELETE; }
        else if (Trigger.isAfter && Trigger.isUndelete)  { this.context = TriggerContext.AFTER_UNDELETE; }
    }

    @TestVisible
    private Boolean validateRun() {
        if (!this.isTriggerExecuting || this.context == null) {
            throw new TriggerHandlerException('TriggerHandler.run() called outside of trigger execution.');
        }
        return !bypassedHandlers.contains(getHandlerName());
    }

    private void addToLoopCount() {
        if (this.maxLoopCount < 0) {
            return;
        }
        String key = getHandlerName() + '.' + this.context;
        Integer current = loopCountMap.containsKey(key) ? loopCountMap.get(key) : 0;
        current++;
        loopCountMap.put(key, current);
        if (current > this.maxLoopCount) {
            throw new TriggerHandlerException(
                getHandlerName() + ' reached the maximum loop count of ' + this.maxLoopCount + ' for ' + this.context + '.'
            );
        }
    }

    @TestVisible
    private String getHandlerName() {
        return String.valueOf(this).substring(0, String.valueOf(this).indexOf(':'));
    }

    public class TriggerHandlerException extends Exception {}
}
