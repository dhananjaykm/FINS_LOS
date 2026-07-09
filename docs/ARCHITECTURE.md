# Loan Origination & Servicing System - Architecture (High Level)

Pro-code Salesforce platform built entirely in Apex + LWC (no Flows). Declarative automation is intentionally implemented in Apex and annotated with `@flow-candidate` comments so it can later be converted to the equivalent Flow type (record-triggered, schedule-triggered, screen, platform-event). This document captures the high-level architecture and the primary flows.

## 1. Layered architecture

```mermaid
flowchart TB
  subgraph UI [Presentation - LWC + VF]
    Console[loanProcessingConsole]
    Wizard[loanApplicationWizard]
    Dash[loanDashboard]
    Alerts[consumerAlerts]
    Stages["loanStage* components"]
    VF["LoanSanctionLetter VF (PDF)"]
  end

  subgraph CTRL [Controller layer - AuraEnabled]
    LPC[LoanProcessingController]
    LDC[LoanDashboardController]
    LAC[LoanApplicationController]
    LProdC[LoanProductController]
    CAC[ConsumerAlertController]
  end

  subgraph SVC [Service layer]
    LAS[LoanApplicationService]
    EMIS[EMIScheduleService]
    COMM[CommissionService]
    ASSET[AssetService]
    PARTY[PartyService]
    CAS[ConsumerAlertService]
    DOC[DocumentGenerationService]
    ILS[IntegrationLogService]
  end

  subgraph ENG [Domain engines]
    ELIG[EligibilityEngine]
    WF[WorkflowEngine]
    APR[ApprovalEngine]
    DCE[DocumentChecklistEngine]
    EMIC[EMICalculator]
  end

  subgraph DATA [Data access + framework]
    SEL["Selectors (App, Product)"]
    TH[TriggerHandler framework]
    CONST["LOSConstants / LOSUtils"]
  end

  subgraph PLAT [Platform data]
    OBJ["Custom objects + standard Account/Contact/Asset/Case"]
    CMDT["Custom Metadata (7 types)"]
  end

  UI --> CTRL
  CTRL --> SVC
  SVC --> ENG
  SVC --> SEL
  ENG --> SEL
  SEL --> OBJ
  TH --> SVC
  ENG --> CONST
  SVC --> CMDT
```

## 2. Origination journey (state machine)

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

Stage sequences are product-specific (Home, Personal, Gold, Auto, MSME, Agriculture, plus fast-track BNPL/POS/Microfinance) and resolved by `WorkflowEngine` from `Product_Rules__c` or built-in defaults.

## 3. Event-driven automation

Apex trigger handlers run after-save orchestration and publish Platform Events; Apex subscriber triggers consume them and continue processing, decoupling integrations from the originating transaction.

```mermaid
flowchart LR
  subgraph Origination [Record transaction]
    LAT["LoanApplicationTrigger -> Handler"]
    LACT["LoanAccountTrigger -> Handler"]
  end

  subgraph Publish [Platform events]
    E1[Loan_Stage_Changed__e]
    E2[Loan_Decision_Made__e]
    E3[Disbursement_Status__e]
  end

  subgraph Callbacks [Inbound integration events]
    B[Bureau_Response__e]
    K[KYC_Response__e]
    P[Penny_Drop_Response__e]
  end

  subgraph Subscribers [Apex event subscriber triggers]
    SUB["LoanStageChangedTrigger / BureauResponseTrigger / KycResponseTrigger / PennyDropResponseTrigger -> LoanEventSubscriber"]
  end

  subgraph Async [Async callouts]
    BQ[BureauPullQueueable]
    PQ[PennyDropQueueable]
  end

  LAT -->|publish| E1
  LAT -->|publish| E2
  LACT -->|publish| E3
  LAT -->|enqueue| BQ
  LAT -->|enqueue| PQ
  BQ -->|publish| B
  PQ -->|publish| P
  E1 --> SUB
  B --> SUB
  K --> SUB
  P --> SUB
  SUB --> Records["Update Loan_Application__c / Consumer_Alert__c"]
```

## 4. Async eligibility + bureau sequence

```mermaid
sequenceDiagram
  participant U as Underwriter/LWC
  participant C as LoanProcessingController
  participant S as LoanApplicationService
  participant E as EligibilityEngine
  participant Q as BureauPullQueueable
  participant EV as Bureau_Response__e
  participant Sub as BureauResponseTrigger

  U->>C: Submit application
  C->>S: runEligibilityCheck()
  S->>E: evaluate(app, parties)
  E-->>S: EligibilityResult
  S->>Q: enqueue bureau pull (async)
  Q->>EV: publish response (idempotent)
  EV->>Sub: deliver event
  Sub->>S: persist score + advance/branch
  Sub-->>U: Consumer alert / status update
```

## 5. Batch daily operations chain

`LOSDailyOpsScheduler` enqueues the nightly chain in dependency order; each job is restartable, bulk-safe, and logs failures to `Integration_Log__c`.

```mermaid
flowchart LR
  SCHED[LOSDailyOpsScheduler] --> A[InterestAccrualBatch]
  A --> B[EMIPostingBatch]
  B --> C[DPDUpdateBatch]
  C --> D[NPAClassificationBatch]
  D --> E[LateFeeBatch]
  E --> F[CommissionPayoutBatch]
  F --> G[OfferExpiryBatch]
  G --> H[StaleApplicationBatch]
  H --> I[SLABreachBatch]
  I --> J[ConsumerAlertRefreshBatch]
  J --> K[IntegrationRetryBatch]
  K --> L[RollupRecalcBatch]
```

## 6. Servicing lifecycle

```mermaid
flowchart TB
  Sanction[Sanction approved] --> Disb[Disbursement__c]
  Disb --> LA["Loan_Account__c (after-insert trigger)"]
  LA --> Asset["standard Asset + Insurance child Assets"]
  LA --> EMI["EMI_Schedule__c (generated)"]
  LA --> Comm[Commission__c accrual]
  EMI --> Pay[Loan_Repayment__c postings]
  Pay --> DPD["DPD / NPA classification"]
  DPD --> BadDebt[Consumer_Alert__c: Overdue/Bad Debt]
  Pay --> Dispute["Case: Transaction Dispute"]
  Dispute --> Resolve["DisputeResolutionAction -> adjustment/reversal"]
```

## 7. Domain data model (key entities)

```mermaid
erDiagram
  Account ||--o{ Contact : has
  Account ||--o{ LoanApplication : borrows
  LoanProductMaster ||--o{ ProductRules : configures
  LoanProductMaster ||--o{ LoanApplication : type
  LoanApplication ||--o{ LoanParty : parties
  LOSApplicant ||--o{ LoanParty : plays
  LoanApplication ||--o{ Collateral : secured_by
  Collateral ||--o{ CollateralValuation : valued
  Collateral ||--o{ CollateralCharge : charged
  LOSApplicant ||--o{ PartyLiability : owes
  LoanApplication ||--|| LoanOffer : offer
  LoanApplication ||--o{ Disbursement : disburses
  LoanApplication ||--|| LoanAccount : books
  LoanAccount ||--o{ EMISchedule : schedule
  LoanAccount ||--o{ LoanRepayment : repayments
  LoanAccount ||--|| Asset : creates
  Asset ||--o{ Asset : parentChild
  Asset ||--o{ AssetPartyRole : owners
  LoanAccount ||--o{ InsurancePolicy : covered
  LoanApplication ||--o{ Commission : earns
  CommissionPlan ||--o{ Commission : governs
  LendingGroup ||--o{ GroupMember : members
  Account ||--o{ MerchantStore : stores
  LoanAccount ||--o{ Case : disputes
  Account ||--o{ ConsumerAlert : alerts
```

## 8. Document generation

```mermaid
flowchart LR
  Trigger["On sanction (record-trigger) or on-demand"] --> DGS[DocumentGenerationService]
  DGS --> Merge["Gather merge data (app, parties, terms, EMI)"]
  Merge --> VFP["LoanSanctionLetter VF renderAs=pdf"]
  VFP --> CV["ContentVersion + ContentDocumentLink"]
  CV --> Rec[Attached to Loan_Application__c / Loan_Offer__c]
  CV --> Email["Email delivery to applicant"]
```

## 9. Cross-cutting

- Security: services run `with sharing`; SOQL uses `WITH USER_MODE` (before ORDER BY/GROUP BY); the `Loan_Origination_Admin` permission set grants object/field/class/tab/record-type access for all components.
- Configurability: 7 Custom Metadata Types drive SLA, approval matrix, stage transitions, notifications, batch config, payment terms, and document templates - no hardcoded policy.
- Reliability: idempotent batch postings and event handling, `Integration_Log__c` for retry/replay, and the `TriggerHandler` framework provides bypass + recursion control.
- Flow conversion: every record-trigger, scheduled, screen, and platform-event automation carries a `@flow-candidate` annotation; `git grep "@flow-candidate"` yields the full conversion backlog.

## 10. Component inventory (summary)

- LWC (20): `loanProcessingConsole`, `loanApplicationWizard`, `loanDashboard`, `consumerAlerts`, `loanStageKYC/CreditBureau/CreditAssessment/Underwriting/Sanction/Disbursement/Action`, `loanWorkflowProgress`, `loanApplicationHeader/List`, `loanOfferView`, `loanEligibilityChecker`, `documentChecklist`, `collateralForm`, `applicantDetailsForm`, `loanProductSelector`.
- Apex services/engines/selectors/util as in Section 1; invocable actions: `EligibilityAction`, `WorkflowAdvanceAction`, `DuplicateApplicationAction`, `NotificationAction`, `PublishLoanEventAction`, `DisputeResolutionAction`.
- Triggers (7): `LoanApplicationTrigger`, `LOSApplicantTrigger`, `LoanAccountTrigger`, and event subscribers `LoanStageChangedTrigger`, `BureauResponseTrigger`, `KycResponseTrigger`, `PennyDropResponseTrigger`.
- Async: 2 Queueables, 12 Batch classes + `LOSDailyOpsScheduler`.
- Platform Events (6), Custom Metadata Types (7), Queues (6), and 25+ objects (custom + standard Account/Contact/Asset/Case).
