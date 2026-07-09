/**
 * @description Unit tests for the TriggerHandler base framework: bypass API,
 *              run-outside-trigger guard, and loop-count configuration.
 * @author      LOS Team
 */
@IsTest
private class TriggerHandlerTest {

    @IsTest
    static void bypassApi_addClearAndCheck() {
        System.assertEquals(false, TriggerHandler.isBypassed('Foo'), 'Not bypassed initially');
        TriggerHandler.bypass('Foo');
        System.assertEquals(true, TriggerHandler.isBypassed('Foo'), 'Should be bypassed');
        TriggerHandler.clearBypass('Foo');
        System.assertEquals(false, TriggerHandler.isBypassed('Foo'), 'Cleared');

        TriggerHandler.bypass('A');
        TriggerHandler.bypass('B');
        TriggerHandler.clearAllBypasses();
        System.assertEquals(false, TriggerHandler.isBypassed('A'), 'All cleared');
        System.assertEquals(false, TriggerHandler.isBypassed('B'), 'All cleared');
    }

    @IsTest
    static void run_outsideTrigger_throws() {
        TriggerHandler handler = new TriggerHandler();
        handler.setMaxLoopCount(5);
        handler.clearMaxLoopCount();
        Boolean threw = false;
        try {
            handler.run();
        } catch (TriggerHandler.TriggerHandlerException e) {
            threw = true;
        }
        System.assertEquals(true, threw, 'run() outside trigger context must throw');
    }
}
