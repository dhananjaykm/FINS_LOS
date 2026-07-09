/**
 * @description Invocable wrapper around LoanApplicationService.runEligibilityCheck so
 *              eligibility can be triggered from Flow, process automation, or batch.
 *
 * @flow-candidate
 * @flow-type   Autolaunched Flow
 * @flow-action EligibilityAction.run
 * @author      LOS Team
 */
public with sharing class EligibilityAction {

    public class Result {
        @InvocableVariable public Boolean eligible;
        @InvocableVariable public String notes;
    }

    @InvocableMethod(label='Run Loan Eligibility'
                     description='Evaluates eligibility for each application id and persists the result')
    public static List<Result> run(List<Id> applicationIds) {
        List<Result> results = new List<Result>();
        LoanApplicationService svc = new LoanApplicationService();
        for (Id appId : applicationIds) {
            Result r = new Result();
            try {
                EligibilityEngine.EligibilityResult er = svc.runEligibilityCheck(appId);
                r.eligible = er.eligible;
                r.notes = String.join(er.eligible ? er.passedChecks : er.failureReasons, '\n');
            } catch (Exception e) {
                r.eligible = false;
                r.notes = 'Eligibility error: ' + e.getMessage();
            }
            results.add(r);
        }
        return results;
    }
}
