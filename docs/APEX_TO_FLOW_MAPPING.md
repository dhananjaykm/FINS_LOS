# Apex to Flow Conversion Mapping

This is the "apex2flow" conversion backlog. Every Apex automation in the system carries a `@flow-candidate` comment block; this document consolidates them into a single mapping so each can be converted to the equivalent Salesforce Flow when desired.

Source of truth: `git grep "@flow-candidate"` in `force-app/`. The tables below are generated from those annotations.

Legend for "Convertibility":
- Direct - can be rebuilt as a Flow with little/no Apex.
- Flow + Apex - Flow orchestrates, but calls an invocable Apex action for logic (callouts, bulk math, complex DML).
- Keep in Apex - leave as Apex for governor/volume/callout reasons; a thin Flow may invoke it.

## 1. Record-Triggered Flow candidates

| Apex artifact | Object | Trigger / entry | What it does | Convertibility |
|---|---|---|---|---|
| `LoanApplicationTriggerHandler` (after save) | `Loan_Application__c` | status/stage change | defaults, SLA stamp, publish `Loan_Stage_Changed__e`, route, async eligibility/bureau | Flow + Apex (callouts/eligibility stay in Apex) |
| `LOSApplicantTriggerHandler` | `LOS_Applicant__c` | before/after save | normalize PAN, derive annual income, dedupe, re-KYC flag | Direct (field updates) / Flow + Apex (dedupe) |
| `LoanAccountTriggerHandler` | `Loan_Account__c` | after insert (activation/disbursal) | generate EMI schedule, create Asset + insurance, accrue commission | Flow + Apex (EMIScheduleService / AssetService / CommissionService) |

## 2. Platform-Event-Triggered Flow candidates

| Apex artifact | Event | What it does | Convertibility |
|---|---|---|---|
| `LoanStageChangedTrigger` -> `LoanEventSubscriber` | `Loan_Stage_Changed__e` | fan-out notifications/analytics | Direct (PE-triggered flow + Send Notification) |
| `BureauResponseTrigger` -> `LoanEventSubscriber` | `Bureau_Response__e` | persist bureau score, branch decision | Flow + Apex |
| `KycResponseTrigger` -> `LoanEventSubscriber` | `KYC_Response__e` | update KYC status, advance stage | Flow + Apex |
| `PennyDropResponseTrigger` -> `LoanEventSubscriber` | `Penny_Drop_Response__e` | update bank verification status | Flow + Apex |
| `PublishLoanEventAction` | `Loan_Stage_Changed__e` / `Loan_Decision_Made__e` | publishes domain events | Direct (a record-triggered flow can publish the event) |

## 3. Scheduled (Schedule-Triggered) Flow candidates

| Apex batch | Object focus | Daily job | Convertibility |
|---|---|---|---|
| `InterestAccrualBatch` | `Loan_Account__c` | daily interest accrual | Keep in Apex (high-volume math) |
| `EMIPostingBatch` | `EMI_Schedule__c` | post due EMIs -> `Loan_Repayment__c` | Keep in Apex (volume + idempotency) |
| `DPDUpdateBatch` | `Loan_Account__c` | days-past-due buckets | Keep in Apex |
| `NPAClassificationBatch` | `Loan_Account__c` | SMA/NPA classification | Keep in Apex |
| `LateFeeBatch` | `Loan_Account__c` | penal interest/late fees | Keep in Apex |
| `CommissionPayoutBatch` | `Commission__c` | accrued -> paid + clawback | Flow + Apex |
| `OfferExpiryBatch` | `Loan_Offer__c` | expire stale offers | Direct (scheduled flow can do this) |
| `StaleApplicationBatch` | `Loan_Application__c` | auto-withdraw/remind stale drafts | Direct |
| `SLABreachBatch` | `Loan_Application__c` | TAT breach escalation | Direct / Flow + Apex |
| `ConsumerAlertRefreshBatch` | `Consumer_Alert__c` | generate/expire alerts | Flow + Apex (`ConsumerAlertService`) |
| `IntegrationRetryBatch` | `Integration_Log__c` | replay failed callbacks | Keep in Apex (callouts) |
| `RollupRecalcBatch` | `Loan_Application__c` | recompute rollups/metrics | Keep in Apex |
| `LOSDailyOpsScheduler` | - | orchestrates the nightly chain | Flow + Apex (a scheduled flow could invoke each, but chaining stays in Apex) |

## 4. Screen Flow candidates

| Apex / LWC artifact | Screen | What it does | Convertibility |
|---|---|---|---|
| `ConsumerAlertController` + `consumerAlerts` LWC | alert banner/list | acknowledge / dismiss alerts | Flow + Apex (or stay LWC) |
| `DisputeResolutionAction` | dispute resolution | resolve dispute -> adjustment/reversal on `Case` | Screen Flow + Apex action |
| `loanStage*` LWC components | stage actions (KYC, Credit Bureau, Underwriting, Sanction, Disbursement) | guided per-stage data capture | Screen Flow + Apex |
| `loanApplicationWizard` LWC | new application intake | guided application capture | Screen Flow + Apex |

## 5. Autolaunched Flow / Subflow candidates (invocable-ready)

These already expose (or are designed to expose) reusable logic; the ones marked invocable have `@InvocableMethod` today, so a Flow can call them with zero refactor.

| Apex action/service | `@InvocableMethod` today | Purpose | Convertibility |
|---|---|---|---|
| `EligibilityAction.run` | Yes | run eligibility evaluation | Flow + Apex (subflow action) |
| `WorkflowAdvanceAction.advance` | Yes | advance to next stage | Flow + Apex |
| `DuplicateApplicationAction.findDuplicates` | Yes | duplicate detection | Flow + Apex |
| `NotificationAction.notify` | Yes | send notification by `Event_Key__c` | Direct (Send Notification subflow) |
| `PublishLoanEventAction.publish` | Yes | publish platform event | Direct |
| `DisputeResolutionAction.resolve` | Yes | dispute adjustment/reversal | Flow + Apex |
| `WorkflowEngine.getNextStageInvocable` | Yes | next-stage resolution | Flow + Apex |
| `PartyService.aggregateHouseholdIncome / validate` | No (static, ready) | aggregate party income, validate shares | Flow + Apex |
| `EMIScheduleService.generateForAccounts` | No (static, ready) | generate EMI schedule | Flow + Apex |
| `AssetService.createForAccounts` | No (static, ready) | create Asset + insurance | Flow + Apex |
| `CommissionService.accrueForAccounts / clawback` | No (static, ready) | commission accrual/clawback | Flow + Apex |
| `ConsumerAlertService.upsertAlerts / expireAlerts` | No (static, ready) | bulk alert generation | Flow + Apex |
| `DocumentGenerationService.renderForApplication` | No (static, ready) | render sanction/offer PDF | Keep in Apex (VF PDF render) |

## 6. Deliberately kept in Apex (not converted)

Outbound callouts and high-volume financial processing must remain pro-code; a Flow may trigger them but cannot perform them:

- `BureauPullQueueable`, `PennyDropQueueable` - HTTP callouts (Flows cannot make raw callouts; Queueable + Platform Event callback pattern is retained).
- `InterestAccrualBatch`, `EMIPostingBatch`, `DPDUpdateBatch`, `NPAClassificationBatch`, `LateFeeBatch`, `RollupRecalcBatch`, `IntegrationRetryBatch` - bulk/financial batch with idempotency and governor concerns.
- `DocumentGenerationService` + `LoanSanctionLetter` VF - PDF rendering.

## 7. Suggested conversion order (if/when migrating to Flows)

1. Direct, low-risk wins first: `OfferExpiryBatch`, `StaleApplicationBatch`, `NotificationAction`, `PublishLoanEventAction`, `LoanStageChangedTrigger` fan-out.
2. Record-triggered field/defaulting logic on `LOS_Applicant__c` / `Loan_Application__c` (before-save flows), keeping eligibility/callouts as invoked Apex.
3. Screen flows wrapping `loanStage*` / dispute resolution, calling the existing invocable actions.
4. Leave callouts, bulk financial batches, and PDF generation in Apex permanently; invoke them from Flow where orchestration benefits.

To regenerate this mapping after code changes: `git grep -n "@flow-candidate" force-app/`.
