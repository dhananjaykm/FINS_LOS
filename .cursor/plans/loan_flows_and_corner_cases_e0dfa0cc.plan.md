---
name: Loan Flows and Corner Cases
overview: Implement a comprehensive loan corner-case suite plus an expanded financial-services data model (joint-account parties, assets, insurance, liabilities, collateral, commissions, payment terms, and microfinance/BNPL/retail-POS lending) entirely in Apex + LWC (no Flows), using Salesforce standard Account/Contact/Asset where they fit, and annotate every automation with standardized flow-conversion comments.
todos:
  - id: p1
    content: "Phase 1 - Foundation metadata: custom fields, CMDT (SLA/approval/transition/notification), platform events, queues, and new objects (EMI_Schedule__c, Integration_Log__c)."
    status: pending
  - id: p2
    content: "Phase 2 - Apex logic layer: state-transition validator, eligibility/approval/SLA/dedupe services and invocable-ready static actions reusing existing engines; establish the flow-candidate comment convention."
    status: pending
  - id: p3
    content: "Phase 3 - Record-trigger automation in Apex trigger handlers (after-update orchestration) for application/applicant/offer/disbursement, each annotated as a record-triggered flow candidate."
    status: pending
  - id: p4
    content: "Phase 4 - Async/scheduled Apex (Schedulable + Batchable + Queueable): offer expiry, SLA breach sweep, stale-draft close, aging reminders, DPD/NPA; annotated as scheduled/async flow candidates."
    status: pending
  - id: p5
    content: "Phase 5 - LWC screens: underwriter decision, disbursement request, offer accept/reject, withdrawal/reopen, reassignment, deviation, KYC; annotated as screen flow candidates."
    status: pending
  - id: p6
    content: "Phase 6 - Event-based Apex: publish platform events + subscribe via __e after-insert triggers for integration callbacks and domain fan-out; annotated as platform-event flow candidates."
    status: pending
  - id: p7
    content: "Phase 7 - Servicing + hardening: EMI schedule/repayments, recursion/idempotency safeguards, permission set updates, Apex test coverage."
    status: pending
  - id: p8
    content: "Phase 8 - Party & joint-account model: map parties to Account/Contact, add Loan_Party__c junction with roles + ownership/liability shares; refactor eligibility to aggregate across parties."
    status: pending
  - id: p9
    content: "Phase 9 - Assets & insurance: create standard Asset on sanction, nest insurance Assets via ParentAsset, add Asset_Party_Role__c and Insurance_Policy__c with premium financing."
    status: pending
  - id: p10
    content: "Phase 10 - Liabilities, collateral, commission, payment terms: Party_Liability__c, expanded Collateral__c + valuation/charge children, Commission_Plan__c/Commission__c with clawback, payment-term config + EMI schedule generation."
    status: pending
  - id: p11
    content: "Phase 11 - Microfinance/BNPL/retail-POS: new record types + products, Lending_Group__c (JLG) + members, merchant Accounts/stores + Product2 financing, instant decisioning and merchant subvention/no-cost EMI."
    status: pending
  - id: p12
    content: "Phase 12 - Consoles + self-service portal: underwriterConsole and repConsole LWC apps, and an Experience Cloud site with self-service apply/track/upload/offer-accept/e-sign LWCs with sharing + guest security."
    status: pending
  - id: p13
    content: "Phase 13 - Document generation: Document_Template__c/mdt, DocumentGenerationService + Visualforce renderAs=pdf, auto-generate sanction/offer letters on sanction, on-demand from consoles, save as Files, and email delivery."
    status: pending
  - id: p14
    content: "Phase 14 - Batch Apex daily operations: LOSBatchBase + LOSDailyOpsScheduler chain; interest accrual, EMI posting/repayments, DPD/NPA, late fees, offer/stale/SLA sweeps, commission payout/clawback, collateral/insurance, integration retries, and rollup recalcs with idempotency + monitoring."
    status: pending
  - id: p15
    content: "Phase 15 - Transaction disputes & case management: standard Case record types + fields + dispute queues/entitlements, DisputeResolutionAction (adjustment/reversal postings + merchant chargeback + provisional credit), and portal raiseCase/myCases LWCs."
    status: pending
  - id: p16
    content: "Phase 16 - Contextual consumer alerts: Consumer_Alert__c object, ConsumerAlertController, consumerAlerts (internal record pages) + consumerAlertsPortal (Experience site) LWCs, ConsumerAlertRefreshBatch generation/expiry, and a scripts/seedConsumerAlerts.apex sample-data script across existing applicants/loans."
    status: pending
isProject: false
---

# Loan Corner Cases: Apex + LWC Implementation (Flow-Conversion Annotated)

This is a design-only plan (no implementation yet). Everything is built in Apex + LWC; no Flows are created. Instead, each automation carries a standardized comment block that documents exactly which Flow type it maps to, so a later "apex2flow" conversion is mechanical. Logic reuses the existing services (`LoanApplicationService`, `EligibilityEngine`, `WorkflowEngine`, `ApprovalEngine`, `DocumentChecklistEngine`, `EMICalculator`, `LOSUtils`, `LOSConstants`) and the `TriggerHandler` framework.

## 1. Architecture

All automation runs in Apex; LWC provides the guided UX. Platform Events are still defined and used, but they are published and consumed in Apex (via after-insert triggers on the `__e`), not Flows.

```mermaid
flowchart LR
  subgraph Apex [Apex automation]
    TR["Trigger handlers (after-save)"]
    SCH["Schedulable + Batchable"]
    Q[Queueable callouts]
    PET["Platform Event __e after-insert trigger"]
  end
  subgraph UI [LWC]
    SCR["Guided screen components"]
  end
  subgraph Domain [Domain layer]
    SVC[Services + Engines]
  end
  SCR --> SVC
  TR --> SVC
  SCH --> SVC
  Q --> SVC
  PET --> SVC
  Q -->|publish| PET
  TR -->|publish| PET
```

Every box above gets a `@flow-candidate` annotation naming its target Flow type (Section 3).

## 2. Flow-conversion comment convention

A single, greppable tag standard added to Apex classes/methods and LWC components/handlers. A future conversion pass (or `git grep "@flow-candidate"`) yields the full Flow backlog.

Apex (ApexDoc-style block above the method/handler that owns the automation):

```apex
/**
 * @flow-candidate
 * @flow-type    Record-Triggered Flow (after-save, update)
 * @flow-object  Loan_Application__c
 * @flow-entry   ISCHANGED(Application_Status__c) AND Application_Status__c = 'Submitted'
 * @flow-action  EligibilityAction.run / WorkflowAdvanceAction.run
 * @flow-async   run-asynchronously path -> BureauPullQueueable
 * @flow-notes   This after-update block maps 1:1 to a record-triggered flow decision branch.
 */
```

LWC (header comment in `.js` + matching note in `.html`):

```js
/**
 * @flow-candidate
 * @flow-type   Screen Flow
 * @flow-screens Decision -> Reason -> Confirm
 * @flow-action ApprovalRoutingAction.run (invocable-ready)
 * @flow-notes  Each step/section here maps to a Flow screen; wired to Apex for logic.
 */
```

Allowed `@flow-type` values: `Record-Triggered Flow`, `Schedule-Triggered Flow`, `Platform-Event-Triggered Flow`, `Screen Flow`, `Autolaunched Flow (subflow)`.

## 3. Apex + LWC artifact inventory (annotated)

### 3a. Record-triggered automation -> Apex trigger handlers (after-save)
Extend `[LoanApplicationTriggerHandler](force-app/main/default/classes/LoanApplicationTriggerHandler.cls)` and `[LOSApplicantTriggerHandler](force-app/main/default/classes/LOSApplicantTriggerHandler.cls)` with after-update methods (triggers updated to add `after update`), each tagged `@flow-type Record-Triggered Flow`:
- Status/stage change -> stamp `Stage_Entered_Date__c`, compute SLA, publish `Loan_Stage_Changed__e`, notify.
- Submitted -> run eligibility (async via Queueable). Approved -> create sanction/offer. Disbursed -> set `Is_Locked__c`.
- Applicant -> dedupe + re-KYC flag. Offer accepted -> advance. Disbursement -> tranche validation + first-tranche loan account.

### 3b. Scheduled/async automation -> Apex Schedulable/Batchable/Queueable
New classes tagged `@flow-type Schedule-Triggered Flow` or async:
- `OfferExpirySchedulable` + batch, `SLABreachSchedulable`, `StaleApplicationSchedulable`, `DPDClassificationBatch`.
- `BureauPullQueueable`, `PennyDropQueueable`, `CoreLendingSyncQueueable` (retry/backoff + `Integration_Log__c` idempotency), tagged async.

### 3c. Screen UX -> LWC components
New LWCs (alongside existing `loanProcessingConsole`, `loanApplicationWizard`, `loanDashboard`), each tagged `@flow-type Screen Flow`:
- `underwriterDecision`, `disbursementRequest`, `offerAcceptance`, `applicationWithdrawal`, `manualReassignment`, `deviationRequest`, `kycCapture`.
- Expanded-model screens: `partyManager` (add/maintain joint-account parties + shares), `insuranceCapture`, `collateralManager` (+ valuation/charge), `posFinancing` (merchant BNPL/consumer-durable point-of-sale), `groupLending` (JLG/SHG group + members).
- `consumerAlerts`: contextual alert banner/list placed on `Account`, `Contact`, `Loan_Application__c`, and `Loan_Account__c` record pages (acknowledge/dismiss actions).
- Each calls invocable-ready Apex static methods (also exposed `@AuraEnabled`).

### 3d. Event-based automation -> Apex on Platform Events
- Publish events from services/queueables via `EventBus.publish`.
- Subscribe with after-insert Apex triggers on each `__e`, tagged `@flow-type Platform-Event-Triggered Flow`: integration callbacks (`Bureau_Response__e`, `KYC_Response__e`, `Penny_Drop_Response__e`, `Disbursement_Status__e`) and internal fan-out (`Loan_Stage_Changed__e`, `Loan_Decision_Made__e`).

### 3e. Reusable logic -> invocable-ready Apex actions
Static methods (also `@InvocableMethod`-annotated for zero-friction future Flow calls), tagged `@flow-type Autolaunched Flow (subflow)`: `EligibilityAction`, `WorkflowAdvanceAction`, `ApprovalRoutingAction`, `SanctionOfferAction`, `OfferExpiryAction`, `DisbursementAction`, `StateTransitionValidatorAction`, `SLAComputeAction`/`SLAEscalationAction`, `DuplicateApplicationAction`, `NotificationAction`, `PublishLoanEventAction`.

## 4. Supporting metadata to add (config-driven)

New fields on `[Loan_Application__c](force-app/main/default/objects/Loan_Application__c/Loan_Application__c.object-meta.xml)`:
- `Stage_Entered_Date__c`, `SLA_Due_Date__c`, `SLA_Breached__c`, `Days_In_Stage__c` (formula).
- `Is_Locked__c`, `Deviation_Requested__c`/`Deviation_Approved__c`, `Co_Applicant_Required__c`.
- `Total_Disbursed__c`, `Outstanding_Conditions__c`, `Escalation_Level__c`, `Last_Activity_Date__c`.
- `External_Bureau_Status__c`, `KYC_Status__c`, `Penny_Drop_Status__c`.

Other objects: `Loan_Offer__c` add `Accepted`/`Rejected`/`Expired` + `Acceptance_Date__c`; `Disbursement__c` add `Failure_Reason__c` + reversal flag.

New objects: `EMI_Schedule__c`/`Loan_Repayment__c` (schedule, DPD, NPA); `Integration_Log__c` (idempotency key, payload, retries); optional `Loan_Exception_Request__c`. The party/asset/insurance/liability/collateral/commission objects and the standard `Account`/`Contact`/`Asset`/`Product2` usage are detailed in Section 5; microfinance/BNPL/POS objects in Section 6.

Custom Metadata Types: `LOS_SLA_Config__mdt`, `LOS_Approval_Matrix__mdt`, `LOS_Stage_Transition__mdt`, `LOS_Notification__mdt`.

Platform Events: `Loan_Stage_Changed__e`, `Loan_Decision_Made__e`, `Disbursement_Status__e`, `Bureau_Response__e`, `KYC_Response__e`, `Penny_Drop_Response__e`.

Queues: Underwriting, Approval L1/L2/L3, Operations, Escalations.

## 5. Expanded financial-services data model (hybrid: standard + custom)

Parties use standard `Account`/`Contact`; the financed loan and add-ons use standard `Asset`; loan-specific entities are custom. `LOS_Applicant__c` is retained as the per-individual KYC/financial profile and linked to a `Contact` (and `Account` for entities).

```mermaid
erDiagram
  Account ||--o{ Contact : has
  Account ||--o{ LoanApplication : borrows
  LoanApplication ||--o{ LoanParty : parties
  LOSApplicant ||--o{ LoanParty : plays
  Contact ||--o{ LOSApplicant : profile
  LoanParty }o--|| RoleEnum : role
  LoanApplication ||--|| LoanAccount : books
  LoanAccount ||--|| Asset : creates
  Asset ||--o{ Asset : parentChild
  Asset ||--o{ AssetPartyRole : owners
  LOSApplicant ||--o{ AssetPartyRole : owns
  LoanAccount ||--o{ InsurancePolicy : covered_by
  InsurancePolicy ||--|| Asset : as_child_asset
  LOSApplicant ||--o{ PartyLiability : owes
  LoanApplication ||--o{ Collateral : secured_by
  Collateral ||--o{ CollateralValuation : valued
  Collateral ||--o{ CollateralCharge : charged
  LOSApplicant ||--o{ Collateral : owns
  LoanApplication ||--o{ Commission : earns
  Account ||--o{ Commission : payee_partner
  CommissionPlan ||--o{ Commission : governs
  LoanAccount ||--o{ EMISchedule : schedule
```

Party / joint accounts:
- `Loan_Party__c` (junction, MD to `Loan_Application__c`): `Party_Account__c` (Account), `Party_Contact__c` (Contact), `Applicant__c` (LOS_Applicant__c), `Role__c` (Primary Borrower, Co-Borrower, Co-Applicant, Guarantor, Nominee, Beneficial Owner), `Is_Primary__c`, `Ownership_Share__c` (%), `Liability_Share__c` (%), `Income_Considered__c`.
- Eligibility (`EligibilityEngine`) refactored to aggregate income/liabilities across all considered parties; co-applicant/guarantor required above thresholds.

Assets + insurance (standard `Asset`):
- On sanction, create a standard `Asset` representing the loan/financed product (`@flow-candidate` Record-Triggered Flow); link to `Loan_Account__c`.
- Add-ons (insurance) created as child `Asset` records via `ParentAsset`, giving the loan-asset hierarchy the user asked for.
- `Asset_Party_Role__c` (custom): Asset + party + `Role__c` (Owner, Co-owner, Nominee) + `Ownership_Share__c` for the party-financial-asset relationship and joint ownership.
- `Insurance_Policy__c`: links to `Loan_Account__c`/`Asset`, `Policy_Type__c` (Credit Life, Property, Motor, Health, GAP), provider, premium, sum assured, term, nominee party, `Premium_Financed__c` (premium folded into the loan), status.

Liabilities + collateral:
- `Party_Liability__c`: `Applicant__c`/Party, `Liability_Type__c` (Term Loan, Credit Card, Overdraft, BNPL), lender, outstanding, EMI, remaining tenure, `Is_Closed__c`; feeds FOIR/DTI.
- Expand existing `[Collateral__c](force-app/main/default/objects/Collateral__c/Collateral__c.object-meta.xml)`: `Collateral_Type__c`, owner party, `Charge_Type__c` (Mortgage/Hypothecation/Pledge/Lien), `Charge_Status__c`, encumbrance, linked `Asset`/`Insurance_Policy__c`.
- Children: `Collateral_Valuation__c` (valuation history, valuer, value, date, LTV) and `Collateral_Charge__c` (charge/lien creation + satisfaction tracking).

Commission model:
- Partners/DSAs/dealers = `Account` (Partner record type).
- `Commission_Plan__c` (or `LOS_Commission__mdt`): scope (channel/partner/product), method (% of disbursed, flat, slab), payout schedule, clawback rules.
- `Commission__c`: `Loan_Application__c`/`Loan_Account__c`, payee Account, plan, amount, `Status__c` (Accrued/Approved/Paid/Clawback), payout date. Accrue on disbursement (record-trigger), pay on schedule (scheduled), clawback on early closure/NPA.

Payment terms:
- Config via `LOS_Payment_Term__mdt` / fields on product + application: frequency (Monthly/Fortnightly/Weekly/Daily/Bullet), first-EMI date, moratorium, grace period, step-up/down, prepayment + late-fee rules, no-cost-EMI/subvention.
- `EMI_Schedule__c` rows generated from payment terms at booking (`@flow-candidate` Record-Triggered/Autolaunched); drives DPD/servicing.

Transaction disputes & case management (standard `Case`, hybrid):
- Use standard `Case` with record types `Transaction_Dispute`, `Service_Request`, `Complaint`. Custom fields: `Loan_Account__c`, `Loan_Repayment__c` (disputed transaction), `Disputed_Amount__c`, `Dispute_Reason__c` (Duplicate Debit, Amount Mismatch, Unauthorized, EMI Not Reflected, Service Issue), `Resolution_Type__c`, `Provisional_Credit__c`, `Resolution_Notes__c`.
- Lifecycle: New -> Under Investigation -> Provisional Credit (optional) -> Resolved / Rejected, driven by Case status + record-trigger automation (`@flow-candidate Record-Triggered Flow`) and assignment to dispute queues; Entitlements/Milestones for SLA with escalation via the SLA batch.
- `DisputeResolutionAction` (invocable-ready): on resolution, post an adjustment/reversing `Loan_Repayment__c` and update `Loan_Account__c` outstanding; raise merchant chargeback for BNPL/POS disputes; provisional credit reversed on rejection.

Contextual consumer alerts:
- `Consumer_Alert__c`: lookups to `Account`/`Contact` (consumer), `Loan_Application__c`, `Loan_Account__c`, `Case`; fields `Alert_Type__c` (Transaction Dispute, Pending EMI, Overdue/Bad Debt/NPA, Offer Expiring, Document Pending, Insurance Renewal, KYC Update Needed), `Severity__c` (Info/Warning/Critical), `Title__c`, `Message__c`, `Action_Label__c`/`Action_URL__c`, `Status__c` (Active/Acknowledged/Dismissed/Expired), `Effective_Date__c`, `Expiry_Date__c`, `Is_Customer_Visible__c`.
- Generated/expired by record-trigger automation and the daily batch layer (DPD/NPA -> bad debt, EMI posting -> pending EMI, dispute Case -> dispute alert, offer expiry, document/insurance/KYC) - annotated as Record-Triggered / Schedule-Triggered flow candidates; de-duplicated per consumer + type + loan.
- Surfaced by `ConsumerAlertController` (`with sharing`, `WITH USER_MODE`) filtered by context and `Is_Customer_Visible__c`.

## 6. Microfinance, BNPL, and retail-POS lending

Delivered on the same `Loan_Application__c` via new record types + product categories (reusing the origination engine), plus fast-track stages and instant decisioning.

- New record types: `Microfinance_Loan`, `BNPL`, `Consumer_Durable_Loan` (retail POS); new `Loan_Product_Master__c` categories + `Workflow_Type__c` values with short stage sequences in `WorkflowEngine`.
- BNPL / retail-POS:
  - Merchant = `Account` (Merchant record type) with `Merchant_Store__c` locations; financed item = `Product2` on the application (down payment, short tenor, no-cost EMI, merchant subvention captured in commission/payment terms).
  - Instant decisioning: synchronous eligibility on submit with auto-approve under a ticket-size cap (`@flow-candidate` Record-Triggered Flow + Screen Flow for the POS clerk LWC `posFinancing`).
- Microfinance (JLG/SHG group lending):
  - `Lending_Group__c` (group/center) + `Group_Member__c` (junction to parties) with joint-liability guarantee; weekly/fortnightly collections via payment terms; small-ticket caps.
  - Group-level disbursement and collection rollups; member delinquency affects group.

## 7. Consoles, self-service portal, and document generation

### 7a. Underwriter console (internal LWC app)
- New LWC `underwriterConsole` (Lightning console-style app + tab): work queue from assigned/queued applications, application 360 (parties, liabilities, collateral + valuations, credit assessment, eligibility result, policy checks), and decisioning (approve / reject / request deviation / refer) via `ApprovalRoutingAction`.
- Inline collateral valuation + charge review, document checklist, and one-click document generation (7d).
- Reuses selectors/services; `@flow-candidate Screen Flow` annotations on each decision panel.

### 7b. Rep console (sales / relationship manager LWC app)
- New LWC `repConsole`: pipeline (Lead -> Application -> Offer -> Disbursed), customer 360 (Account/Contact + loans + assets), quick-create application via `loanApplicationWizard`, offer issuance/tracking, tasks/follow-ups, and SLA/aging indicators.
- Surfaces commissions for the rep/partner and next-best-action prompts.

### 7c. Self-service loan application (Experience Cloud portal)
- New Digital Experience (Experience Cloud) site with community-targeted LWCs (`target=lightningCommunity__Page`): `selfServiceApply` (guided application), `myLoans` (status tracker), `documentUpload`, `offerAcceptancePortal`, `eSignPortal`, `raiseCase` (raise a transaction dispute / service request / complaint with evidence upload), `myCases` (track + respond to cases), and `consumerAlertsPortal` (contextual alerts on the portal home + loan detail pages).
- Authenticated applicant community users mapped to `Contact`/`Account`; guest access only for the entry/apply step where appropriate.
- Apex controllers run `with sharing` + `WITH USER_MODE`; sharing sets / sharing-by-Account for applicants to see only their own records; reCAPTCHA/rate-limit on guest submit; file-upload size/type limits.
- Submissions feed the same `Loan_Application__c` origination engine; `@flow-candidate Screen Flow` for the apply journey.

### 7d. Document generation (Apex + Visualforce renderAs=pdf)
- `Document_Template__c` / `LOS_Document_Template__mdt`: template type (Sanction Letter, Offer Letter, Loan Agreement, Welcome/Disbursement Letter, NOC/Foreclosure), body with merge fields, active version.
- `DocumentGenerationService` (Apex): gathers merge data (application, parties, product, sanction terms, EMI schedule, charges, insurance, commission), renders via a thin Visualforce page (`renderAs="pdf"`), and saves output as `ContentVersion` + `ContentDocumentLink` on the `Loan_Application__c`/`Loan_Offer__c`.
- Generation points: auto-generate Sanction + Offer letters on sanction (`@flow-candidate Record-Triggered Flow`), on-demand from the underwriter/rep consoles (`@flow-candidate Screen Flow`), and email delivery to the applicant; e-sign handoff via platform event (`@flow-candidate Platform-Event-Triggered Flow`).
- Bulk/scheduled regeneration handled by Batchable for re-issued offers.

## 8. Batch Apex for daily operations

A dedicated, restartable batch layer processes daily transactions and updates records. A reusable base + one nightly scheduler chains the jobs in dependency order.

Framework:
- `LOSBatchBase` implements `Database.Batchable<SObject>`, `Database.Stateful` (counters), and (where needed) `Database.AllowsCallouts`; per-record try/catch, failures captured to `Integration_Log__c`, partial-success, and an ops email summary in `finish()`.
- Configurable scope size + enable/disable per job via `LOS_Batch_Config__mdt`.
- `LOSDailyOpsScheduler` (Schedulable) runs nightly and chains jobs via `finish()` -> next `Database.executeBatch`. Annotated `@flow-candidate Schedule-Triggered Flow` (orchestration) / async.

Daily jobs (transaction processing + record updates), each annotated as a scheduled/async flow candidate:
- `InterestAccrualBatch` -> daily interest accrual on `Loan_Account__c` outstanding.
- `EMIPostingBatch` -> post due installments from `EMI_Schedule__c`, create `Loan_Repayment__c` transactions, update outstanding balance, EMI paid/remaining, next-EMI date (idempotent by schedule-row + date).
- `DPDUpdateBatch` -> compute days-past-due + bucket; flag overdue.
- `NPAClassificationBatch` -> SMA-0/1/2 and NPA classification from DPD.
- `LateFeeBatch` -> penal interest / late fees on overdue.
- `OfferExpiryBatch` / `StaleApplicationBatch` -> expire offers; auto-withdraw/close stale drafts + reminders.
- `SLABreachBatch` -> detect TAT breaches, set `Escalation_Level__c`, escalate.
- `CommissionPayoutBatch` -> accrued -> approved/paid per schedule; clawback on early closure/NPA.
- `CollateralRevaluationBatch` / `InsuranceRenewalBatch` -> flag revaluation due; policy lapse/renewal + premium financing.
- `DisbursementRetryBatch` / `IntegrationRetryBatch` -> retry failed disbursements/integration callbacks from `Integration_Log__c` (idempotent).
- `RollupRecalcBatch` -> recompute `Total_Disbursed__c`, `Last_Activity_Date__c`, portfolio metrics for dashboards.
- `ConsumerAlertRefreshBatch` -> generate/refresh/expire `Consumer_Alert__c` records (pending EMI, overdue/bad-debt, dispute, offer-expiring, document/insurance/KYC) per consumer.

Recommended nightly chain order: accrual -> EMI posting -> DPD -> NPA -> late fee -> commission/clawback -> offer/stale/SLA sweeps -> collateral/insurance -> retries -> rollups.

Operational safeguards: idempotent posting (no double-debit on re-run), holiday/month-end/short-month calendar handling, partial/prepayment mid-cycle accrual adjustment, `FOR UPDATE` locking to avoid concurrent-update conflicts, governor-safe scope sizes, and `AsyncApexJob` monitoring + alerting on failed/long-running jobs.

## 9. Corner-case catalog (and where handled)

Validation and state integrity (Apex before/after triggers + validation rules + `StateTransitionValidatorAction`):
- Amount/tenure outside product min/max; negative/zero; sanction > requested.
- Invalid stage transitions/regression (state machine via `LOS_Stage_Transition__mdt`).
- Edit/disbursement after lock; mandatory rejection/deviation reasons.
- Duplicate application (applicant+product within N days); duplicate/format PAN/Aadhaar.
- Age within bounds at application and at maturity (age + tenure <= max age).
- Co-applicant/guarantor required above threshold.

Eligibility and credit (`EligibilityEngine` + `EligibilityAction`):
- FOIR/DTI over max; score below cutoff; thin-file/no-history; bureau failure/timeout.
- Declared vs verified income mismatch; LTV over max; over-leverage/multiple active loans.
- Negative/insufficient eligible amount -> auto-reject or down-sell.

Approval/authority (`ApprovalEngine` + `ApprovalRoutingAction`):
- Amount-band routing (L1/L2/L3); deviation needs higher authority; self-approval blocked.
- Approval timeout -> escalate; recall/withdraw; delegated/out-of-office; parallel vs sequential.

Offer/acceptance: expiry auto-handling; rejection -> re-offer/down-sell; re-pricing; re-KYC after delay.

Disbursement: tranche limits; conditions gating; charge/mortgage before disbursement for secured; bank/IFSC + penny-drop; failed/reversal; disbursement after offer expiry.

SLA/operational: stage TAT breaches -> escalation; aging/no-activity -> reminder/auto-withdraw; document-pending reminders; inactive-owner reassignment.

Integration/async + bulk/governor: async callouts with retry/backoff + idempotency (`Integration_Log__c`); platform-event callbacks; bulkification; recursion guards; mixed-DML avoidance.

Servicing (post-disbursement): EMI schedule generation; overdue/DPD; NPA; foreclosure/prepayment; restructuring.

Party / joint accounts: exactly one Primary Borrower per application; ownership/liability shares sum to 100%; guarantor cannot also be primary; minor/ineligible co-applicant blocked; KYC required for every considered party; deceased/exited party handling.

Assets / insurance: asset created once per loan (idempotent on re-sanction); insurance child-asset orphan prevention; premium-financed amount increases loan/EMI consistently; policy lapse/expiry alerts; nominee required for credit-life; multi-owner asset shares sum to 100%.

Liabilities / collateral: double-counting a liability already closed; collateral LTV breach; under-valued or stale valuation (re-valuation due); charge not created before secured disbursement; charge satisfaction on closure; shared collateral across loans (cross-collateralization); encumbered collateral.

Commission: accrue only on actual disbursed amount; clawback on early closure/NPA/within cooling period; duplicate accrual prevention; payout only after approval; partner inactive/blocked.

Microfinance / BNPL / retail-POS: ticket-size cap for auto-approval; merchant subvention/no-cost-EMI math reconciliation; merchant not onboarded/blocked; duplicate device/customer BNPL velocity limits; JLG group size min/max; group joint-liability on member default; weekly-collection calendar/holidays; down-payment not collected.

Portal / consoles / documents: community user sees only own records (sharing leakage prevention); guest-submit abuse/rate-limit + reCAPTCHA; file-upload size/type/virus limits; concurrent edit/locking between rep, underwriter, and portal; stale offer shown in portal after expiry; document generation governor limits (VF PDF heap/size) and partial-merge with missing data; regenerate supersedes prior letter version; email bounce on delivery; e-sign callback idempotency.

Transaction disputes / cases: duplicate dispute for the same transaction; dispute on already-resolved/closed or non-existent transaction; disputed amount greater than the transaction; provisional-credit reversal on rejection; SLA breach auto-escalation; portal user raising a case on a loan that is not theirs (sharing); evidence attachment size/type limits; reopen window after resolution; merchant chargeback window expiry for BNPL/POS; dispute raised during active NPA/closure.

Consumer alerts: duplicate alerts for the same consumer+type+loan; stale alert not expired after the condition clears; alert visible to wrong portal user (sharing/`Is_Customer_Visible__c`); acknowledged/dismissed alert reappearing; severity escalation (Pending EMI -> Overdue -> Bad Debt) without duplicates; alert without a valid action target.

Batch daily operations: double-posting on re-run (idempotency keys); holiday/weekend + month-end/short-month/leap-year scheduling; prepayment/foreclosure mid-cycle changing accrual; row-lock/`UNABLE_TO_LOCK_ROW` contention; batch timeout/governor limits and scope sizing; chain-failure recovery + resume from last successful job; clawback after commission already paid; partial batch success reconciliation; duplicate scheduled-job instances.

State machine the validator enforces:

```mermaid
stateDiagram-v2
  [*] --> Draft
  Draft --> Submitted
  Submitted --> InProgress
  InProgress --> PendingApproval
  PendingApproval --> Approved
  PendingApproval --> Rejected
  Approved --> Disbursed
  Submitted --> Cancelled
  InProgress --> Cancelled
  Rejected --> Submitted: reopen
  Cancelled --> Submitted: reopen
  Disbursed --> [*]
```

## 10. Cross-cutting concerns
- Ordering/recursion: after-save handler logic guarded by `ISCHANGED`-style prior-value checks + `TriggerHandler.bypass()` + Apex static guard so cascading DML does not re-fire heavy logic.
- Idempotency: external-id keys + `Integration_Log__c`; safe replay for platform-event triggers.
- Bulkification: all actions process lists; nightly jobs are Batchable; callouts are Queueable.
- Error handling: Apex try/catch -> `Integration_Log__c` + admin alert; Queueable retry with backoff and max attempts.
- Security: `WITH USER_MODE`/FLS consistent with existing selectors; update `[Loan_Origination_Admin](force-app/main/default/permissionsets/Loan_Origination_Admin.permissionset-meta.xml)` for new fields/classes.
- Tests: Apex tests for every handler/action/Queueable/Batchable/Schedulable + state-transition matrix + SLA-breach scenarios. The flow-candidate comments are verified by a simple grep audit.

## 11. Suggested phasing
Proceed in the phases captured as todos: foundation metadata, Apex logic layer + comment convention, record-trigger automation, async/scheduled jobs, LWC screens, event-based Apex, servicing + hardening, the expanded financial model (parties, assets/insurance, liabilities/collateral/commission/payment-terms), microfinance/BNPL/retail-POS lending, the consoles + self-service portal and document generation, then the batch Apex daily-operations layer.
