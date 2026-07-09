/**
 * @description Invocable wrapper to advance a loan application to its next workflow
 *              stage. Reuses WorkflowEngine via LoanApplicationService.
 *
 * @flow-candidate
 * @flow-type   Autolaunched Flow
 * @flow-action WorkflowAdvanceAction.advance
 * @author      LOS Team
 */
public with sharing class WorkflowAdvanceAction {

    @InvocableMethod(label='Advance Loan Workflow Stage'
                     description='Advances each application to the next configured stage')
    public static List<String> advance(List<Id> applicationIds) {
        List<String> newStages = new List<String>();
        LoanApplicationService svc = new LoanApplicationService();
        for (Id appId : applicationIds) {
            try {
                newStages.add(svc.advanceStage(appId));
            } catch (Exception e) {
                newStages.add(null);
            }
        }
        return newStages;
    }
}
