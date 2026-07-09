# Class Diagrams - Apex + LWC

UML-style class diagrams (Mermaid) for the Loan Origination & Servicing System, showing the LWC components, their Apex controllers, the service/engine/selector layers, and the trigger framework. Dependencies are derived from the actual `@salesforce/apex/...` imports and Apex references in the codebase.

## 1. LWC to Apex controller wiring

```mermaid
classDiagram
  class loanProcessingConsole { <<LWC>> }
  class loanApplicationList { <<LWC>> }
  class loanStageKYC { <<LWC>> }
  class loanStageCreditBureau { <<LWC>> }
  class loanStageCreditAssessment { <<LWC>> }
  class loanStageUnderwriting { <<LWC>> }
  class loanStageSanction { <<LWC>> }
  class loanStageDisbursement { <<LWC>> }
  class loanStageAction { <<LWC>> }
  class loanApplicationWizard { <<LWC>> }
  class loanOfferView { <<LWC>> }
  class loanWorkflowProgress { <<LWC>> }
  class loanEligibilityChecker { <<LWC>> }
  class documentChecklist { <<LWC>> }
  class loanProductSelector { <<LWC>> }
  class loanDashboard { <<LWC>> }
  class consumerAlerts { <<LWC>> }

  class LoanProcessingController { <<Controller>> }
  class LoanApplicationController { <<Controller>> }
  class LoanDashboardController { <<Controller>> }
  class LoanProductController { <<Controller>> }
  class ConsumerAlertController { <<Controller>> }

  loanProcessingConsole ..> LoanProcessingController
  loanApplicationList ..> LoanProcessingController
  loanStageKYC ..> LoanProcessingController
  loanStageCreditBureau ..> LoanProcessingController
  loanStageCreditAssessment ..> LoanProcessingController
  loanStageUnderwriting ..> LoanProcessingController
  loanStageSanction ..> LoanProcessingController
  loanStageDisbursement ..> LoanProcessingController
  loanStageAction ..> LoanProcessingController
  loanApplicationWizard ..> LoanApplicationController
  loanOfferView ..> LoanApplicationController
  loanWorkflowProgress ..> LoanApplicationController
  loanEligibilityChecker ..> LoanApplicationController
  documentChecklist ..> LoanApplicationController
  loanProductSelector ..> LoanProductController
  loanDashboard ..> LoanDashboardController
  consumerAlerts ..> ConsumerAlertController
```

## 2. Controllers, services, engines, selectors

```mermaid
classDiagram
  class LoanProcessingController {
    <<Controller>>
    +loadApplicationContext(id) ContextDTO
    +searchApplications(filters) List
    +getFilterOptions() Map
    +processKYC(...)
    +pullCreditBureau(...)
    +saveAssessment(...)
    +saveUnderwritingDecision(...)
    +processSanction(...)
    +processDisbursement(...)
    +advanceToNextStage(id)
    +recordApprovalOutcome(...)
  }
  class LoanApplicationController {
    <<Controller>>
    +createApplication(req) Id
    +getApplicationDetail(id) DTO
    +advanceStage(id) String
    +checkEligibility(id) Result
    +getStageProgress(id) List
    +recordSanction(...)
    +submitForApproval(id, comment)
    +rejectApplication(id, reason)
    +updateDocumentStatus(...)
  }
  class LoanDashboardController {
    <<Controller>>
    +getDashboardStats() Stats
    +getPipelineApplications() List
    +getMyWorkQueue() List
    +getApprovalMatrix() List
  }
  class LoanProductController {
    <<Controller>>
    +getActiveProducts() List
  }

  class LoanApplicationService {
    <<Service>>
    +createApplication(req) Id
    +runEligibilityCheck(id) Result
    +advanceStage(id) String
    +recordSanction(...) Id
    +recordDisbursement(...) Id
    +rejectApplication(id, reason)
  }
  class EligibilityEngine {
    <<Engine>>
    +evaluate(app, parties) Result
    +calculateEMI(p, r, n)$ Decimal
  }
  class WorkflowEngine {
    <<Engine>>
    +getWorkflowStages(product) List
    +advanceToNextStage(id, product) String
    +getStageProgress(stage, product) List
    +getNextStageInvocable(reqs)$ List
  }
  class ApprovalEngine {
    <<Engine>>
    +getRequiredApprovalLevel(id) Decision
    +submitForApproval(id, comment) Boolean
  }
  class DocumentChecklistEngine {
    <<Engine>>
    +generateChecklist(id, product)
    +updateDocumentStatus(id, status, remarks)
    +getChecklistSummary(id) Summary
  }
  class EMICalculator {
    <<Util>>
    +calculateEMI(p, r, n)$ Decimal
    +reversePrincipal(emi, r, n)$ Decimal
    +totalInterest(p, r, n)$ Decimal
  }
  class LoanApplicationSelector {
    <<Selector>>
    +selectById(id)
    +selectByStatuses(set)
    +selectDashboardStats()
  }
  class LoanProductSelector {
    <<Selector>>
    +selectActive()
    +selectByIds(set) Map
    +selectByIdWithRules(id)
  }

  LoanProcessingController ..> LoanApplicationService
  LoanProcessingController ..> LoanApplicationSelector
  LoanProcessingController ..> LoanProductSelector
  LoanProcessingController ..> WorkflowEngine
  LoanProcessingController ..> ApprovalEngine
  LoanApplicationController ..> LoanApplicationService
  LoanApplicationController ..> LoanApplicationSelector
  LoanApplicationController ..> LoanProductSelector
  LoanApplicationController ..> WorkflowEngine
  LoanApplicationController ..> ApprovalEngine
  LoanApplicationController ..> DocumentChecklistEngine
  LoanDashboardController ..> LoanApplicationSelector

  LoanApplicationService ..> EligibilityEngine
  LoanApplicationService ..> DocumentChecklistEngine
  LoanApplicationService ..> WorkflowEngine
  LoanApplicationService ..> LoanProductSelector
  LoanApplicationService ..> EMICalculator
  EligibilityEngine ..> EMICalculator
```

## 3. Trigger framework + servicing automation

```mermaid
classDiagram
  class TriggerHandler {
    <<abstract>>
    +run()
    #beforeInsert()
    #beforeUpdate()
    #afterInsert()
    #afterUpdate()
    +bypass(name)$
    +isBypassed(name)$ Boolean
  }
  class LoanApplicationTriggerHandler {
    #beforeInsert()
    #beforeUpdate()
    #afterUpdate()
  }
  class LOSApplicantTriggerHandler {
    #beforeInsert()
    #beforeUpdate()
  }
  class LoanAccountTriggerHandler {
    #afterInsert()
  }

  TriggerHandler <|-- LoanApplicationTriggerHandler
  TriggerHandler <|-- LOSApplicantTriggerHandler
  TriggerHandler <|-- LoanAccountTriggerHandler

  class LoanApplicationTrigger { <<Trigger>> }
  class LOSApplicantTrigger { <<Trigger>> }
  class LoanAccountTrigger { <<Trigger>> }
  LoanApplicationTrigger ..> LoanApplicationTriggerHandler
  LOSApplicantTrigger ..> LOSApplicantTriggerHandler
  LoanAccountTrigger ..> LoanAccountTriggerHandler

  class EMIScheduleService {
    <<Service>>
    +generateForAccounts(accts)$
  }
  class AssetService {
    <<Service>>
    +createForAccounts(accts)$
  }
  class CommissionService {
    <<Service>>
    +accrueForAccounts(accts)$
    +clawback(accts)$
  }
  class PublishLoanEventAction {
    <<Action>>
    +publish(reqs)$
  }

  LoanAccountTriggerHandler ..> EMIScheduleService
  LoanAccountTriggerHandler ..> AssetService
  LoanAccountTriggerHandler ..> CommissionService
  LoanApplicationTriggerHandler ..> PublishLoanEventAction
```

## 4. Invocable actions + servicing services

```mermaid
classDiagram
  class EligibilityAction {
    <<Invocable>>
    +run(reqs)$ List
  }
  class WorkflowAdvanceAction {
    <<Invocable>>
    +advance(reqs)$ List
  }
  class DuplicateApplicationAction {
    <<Invocable>>
    +findDuplicates(reqs)$ List
  }
  class NotificationAction {
    <<Invocable>>
    +notify(reqs)$
  }
  class DisputeResolutionAction {
    <<Invocable>>
    +resolve(reqs)$
  }
  class PartyService {
    <<Service>>
    +aggregateHouseholdIncome(apps)$
    +validateShares(parties)$
  }
  class ConsumerAlertService {
    <<Service>>
    +upsertAlerts(alerts)$
    +expireAlerts(criteria)$
  }
  class DocumentGenerationService {
    <<Service>>
    +renderForApplication(id, templateType)$ ContentVersion
  }

  EligibilityAction ..> EligibilityEngine
  WorkflowAdvanceAction ..> WorkflowEngine
  DisputeResolutionAction ..> ConsumerAlertService
  DocumentGenerationService ..> LoanApplicationSelector
```

## Notes
- `<<...>>` stereotypes: `LWC` (component), `Controller` (`@AuraEnabled`), `Service`, `Engine`, `Selector`, `Util`, `Trigger`, `Invocable` (`@InvocableMethod`), `Action`.
- `$` denotes static methods. `+` public, `#` protected.
- Dependencies (`..>`) reflect real imports/usages; method lists are representative of the key public surface, not exhaustive.
- To re-derive LWC->Apex edges: `git grep "@salesforce/apex/" force-app/main/default/lwc`.
