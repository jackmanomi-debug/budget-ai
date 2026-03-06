;; AI-Powered Public Finance Optimizer
;; A decentralized system for optimizing government budget allocation using AI principles
;; Provides transparent, efficient fund distribution across departments and projects

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_INVALID_DEPARTMENT (err u101))
(define-constant ERR_INSUFFICIENT_FUNDS (err u102))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u103))
(define-constant ERR_ALREADY_EXISTS (err u104))
(define-constant ERR_INVALID_AMOUNT (err u105))
(define-constant ERR_PROPOSAL_EXPIRED (err u106))
(define-constant ERR_NOT_APPROVED (err u107))
(define-constant ERR_INVALID_SCORE (err u108))

;; Maximum values for validation
(define-constant MAX_DEPARTMENTS u50)
(define-constant MAX_PROPOSALS_PER_DEPT u20)
(define-constant MAX_BUDGET_AMOUNT u100000000) ;; 100M STX
(define-constant MIN_PERFORMANCE_SCORE u1)
(define-constant MAX_PERFORMANCE_SCORE u100)
(define-constant BLOCKS_PER_YEAR u52560) ;; Approximately 1 year in blocks

;; Data Variables
(define-data-var total-budget uint u0)
(define-data-var allocated-budget uint u0)
(define-data-var contract-admin principal CONTRACT_OWNER)
(define-data-var department-counter uint u0)
(define-data-var proposal-counter uint u0)
(define-data-var current-fiscal-year uint u2024)

;; Department Data Structure
(define-map departments
  { dept-id: uint }
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    head: principal,
    total-allocated: uint,
    total-spent: uint,
    performance-score: uint,
    priority-level: uint,
    created-at: uint,
    active: bool
  }
)

;; Budget Proposals
(define-map budget-proposals
  { proposal-id: uint }
  {
    dept-id: uint,
    title: (string-ascii 100),
    description: (string-ascii 500),
    requested-amount: uint,
    approved-amount: uint,
    status: (string-ascii 20), ;; "pending", "approved", "rejected", "completed"
    proposed-by: principal,
    created-at: uint,
    deadline: uint,
    risk-level: uint, ;; 1-5 scale
    expected-roi: uint ;; Expected return on investment percentage
  }
)

;; AI Allocation Recommendations
(define-map ai-recommendations
  { dept-id: uint, fiscal-year: uint }
  {
    recommended-amount: uint,
    confidence-score: uint, ;; 1-100
    factors: (list 5 (string-ascii 50)),
    last-updated: uint,
    algorithm-version: (string-ascii 10)
  }
)

;; Historical Performance Data
(define-map performance-history
  { dept-id: uint, year: uint }
  {
    allocated: uint,
    spent: uint,
    efficiency-score: uint,
    projects-completed: uint,
    projects-failed: uint,
    citizen-satisfaction: uint
  }
)

;; Department Name to ID Mapping
(define-map department-names
  { name: (string-ascii 50) }
  { dept-id: uint }
)

;; Allocation History for Audit Trail
(define-map allocation-history
  { allocation-id: uint }
  {
    dept-id: uint,
    amount: uint,
    allocated-by: principal,
    allocated-at: uint,
    purpose: (string-ascii 200),
    fiscal-year: uint
  }
)

(define-data-var allocation-counter uint u0)

;; Private Helper Functions

;; Calculate AI-driven allocation score based on multiple factors
(define-private (calculate-ai-score (dept-id uint) (requested-amount uint))
  (let (
    (dept-data (unwrap! (map-get? departments { dept-id: dept-id }) u0))
    (performance-score (get performance-score dept-data))
    (priority-level (get priority-level dept-data))
    (efficiency-ratio (if (> (get total-allocated dept-data) u0)
                       (/ (* (get total-spent dept-data) u100) (get total-allocated dept-data))
                       u50))
    (base-score (+ (* performance-score u2) (* priority-level u3)))
    (efficiency-bonus (if (< efficiency-ratio u80) u10 u0))
    (amount-factor (if (> requested-amount u1000000) u5 u10))
  )
    (if (< (+ base-score efficiency-bonus amount-factor) u100)
        (+ base-score efficiency-bonus amount-factor)
        u100)
  )
)

;; Validate department exists and is active
(define-private (is-valid-department (dept-id uint))
  (match (map-get? departments { dept-id: dept-id })
    dept (get active dept)
    false
  )
)

;; Calculate total available budget
(define-private (get-available-budget)
  (- (var-get total-budget) (var-get allocated-budget))
)

;; Validate proposal deadline
(define-private (is-proposal-active (proposal-id uint))
  (match (map-get? budget-proposals { proposal-id: proposal-id })
    proposal (< stacks-block-height (get deadline proposal))
    false
  )
)

;; Update department performance score based on historical data
(define-private (update-performance-score (dept-id uint))
  (let (
    (current-year (var-get current-fiscal-year))
    (last-year (- current-year u1))
    (last-performance (map-get? performance-history { dept-id: dept-id, year: last-year }))
  )
    (match last-performance
      perf-data
      (let (
        (efficiency (if (> (get allocated perf-data) u0)
                     (/ (* (get spent perf-data) u100) (get allocated perf-data))
                     u50))
        (success-rate (if (> (+ (get projects-completed perf-data) (get projects-failed perf-data)) u0)
                       (/ (* (get projects-completed perf-data) u100)
                          (+ (get projects-completed perf-data) (get projects-failed perf-data)))
                       u50))
        (new-score (/ (+ efficiency success-rate (get citizen-satisfaction perf-data)) u3))
      )
        (map-set departments
          { dept-id: dept-id }
          (merge (unwrap-panic (map-get? departments { dept-id: dept-id }))
                 { performance-score: (if (< new-score u100) new-score u100) })
        )
        true
      )
      true ;; No historical data yet
    )
  )
)

;; Public Functions

;; Initialize the contract with total budget
(define-public (initialize-budget (total uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (<= total MAX_BUDGET_AMOUNT) ERR_INVALID_AMOUNT)
    (var-set total-budget total)
    (ok total)
  )
)

;; Register a new government department
(define-public (register-department (name (string-ascii 50)) 
                                  (description (string-ascii 200))
                                  (dept-head principal)
                                  (priority uint))
  (let (
    (next-id (+ (var-get department-counter) u1))
  )
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (< (var-get department-counter) MAX_DEPARTMENTS) ERR_INVALID_DEPARTMENT)
    (asserts! (is-none (map-get? department-names { name: name })) ERR_ALREADY_EXISTS)
    (asserts! (and (>= priority u1) (<= priority u5)) ERR_INVALID_AMOUNT)
    
    (map-set departments
      { dept-id: next-id }
      {
        name: name,
        description: description,
        head: dept-head,
        total-allocated: u0,
        total-spent: u0,
        performance-score: u50, ;; Start with neutral score
        priority-level: priority,
        created-at: stacks-block-height,
        active: true
      }
    )
    
    (map-set department-names { name: name } { dept-id: next-id })
    (var-set department-counter next-id)
    (ok next-id)
  )
)

;; Submit a budget proposal
(define-public (submit-proposal (dept-id uint)
                              (title (string-ascii 100))
                              (description (string-ascii 500))
                              (amount uint)
                              (deadline-blocks uint)
                              (risk-level uint)
                              (expected-roi uint))
  (let (
    (next-proposal-id (+ (var-get proposal-counter) u1))
    (dept-data (unwrap! (map-get? departments { dept-id: dept-id }) ERR_INVALID_DEPARTMENT))
  )
    (asserts! (get active dept-data) ERR_INVALID_DEPARTMENT)
    (asserts! (or (is-eq tx-sender (get head dept-data)) 
                  (is-eq tx-sender (var-get contract-admin))) ERR_NOT_AUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (<= amount MAX_BUDGET_AMOUNT) ERR_INVALID_AMOUNT)
    (asserts! (and (>= risk-level u1) (<= risk-level u5)) ERR_INVALID_AMOUNT)
    (asserts! (<= expected-roi u200) ERR_INVALID_AMOUNT) ;; Max 200% ROI
    (asserts! (> deadline-blocks stacks-block-height) ERR_PROPOSAL_EXPIRED)
    
    (map-set budget-proposals
      { proposal-id: next-proposal-id }
      {
        dept-id: dept-id,
        title: title,
        description: description,
        requested-amount: amount,
        approved-amount: u0,
        status: "pending",
        proposed-by: tx-sender,
        created-at: stacks-block-height,
        deadline: deadline-blocks,
        risk-level: risk-level,
        expected-roi: expected-roi
      }
    )
    
    (var-set proposal-counter next-proposal-id)
    (ok next-proposal-id)
  )
)

;; AI-powered budget allocation recommendation
(define-public (generate-ai-recommendation (dept-id uint))
  (let (
    (dept-data (unwrap! (map-get? departments { dept-id: dept-id }) ERR_INVALID_DEPARTMENT))
    (available-budget (get-available-budget))
    (ai-score (calculate-ai-score dept-id u1000000)) ;; Calculate with 1M reference amount
    (base-allocation (/ (* available-budget (get priority-level dept-data)) u15)) ;; Assuming 5 priority levels
    (performance-multiplier (/ (get performance-score dept-data) u50))
    (recommended-amount (/ (* base-allocation performance-multiplier) u2))
    (confidence (if (< (+ ai-score u20) u100) (+ ai-score u20) u100))
  )
    (asserts! (get active dept-data) ERR_INVALID_DEPARTMENT)
    
    (map-set ai-recommendations
      { dept-id: dept-id, fiscal-year: (var-get current-fiscal-year) }
      {
        recommended-amount: recommended-amount,
        confidence-score: confidence,
        factors: (list "performance-score" "priority-level" "budget-availability" "historical-efficiency" "risk-assessment"),
        last-updated: stacks-block-height,
        algorithm-version: "v1.0"
      }
    )
    
    (ok {
      recommended-amount: recommended-amount,
      confidence-score: confidence,
      ai-score: ai-score
    })
  )
)

;; Approve and allocate budget to a proposal
(define-public (approve-proposal (proposal-id uint) (approved-amount uint))
  (let (
    (proposal (unwrap! (map-get? budget-proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
    (dept-data (unwrap! (map-get? departments { dept-id: (get dept-id proposal) }) ERR_INVALID_DEPARTMENT))
    (next-allocation-id (+ (var-get allocation-counter) u1))
  )
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status proposal) "pending") ERR_NOT_APPROVED)
    (asserts! (< stacks-block-height (get deadline proposal)) ERR_PROPOSAL_EXPIRED)
    (asserts! (<= approved-amount (get requested-amount proposal)) ERR_INVALID_AMOUNT)
    (asserts! (>= (get-available-budget) approved-amount) ERR_INSUFFICIENT_FUNDS)
    
    ;; Update proposal status
    (map-set budget-proposals
      { proposal-id: proposal-id }
      (merge proposal {
        approved-amount: approved-amount,
        status: "approved"
      })
    )
    
    ;; Update department allocation
    (map-set departments
      { dept-id: (get dept-id proposal) }
      (merge dept-data {
        total-allocated: (+ (get total-allocated dept-data) approved-amount)
      })
    )
    
    ;; Update allocated budget
    (var-set allocated-budget (+ (var-get allocated-budget) approved-amount))
    
    ;; Record allocation history
    (map-set allocation-history
      { allocation-id: next-allocation-id }
      {
        dept-id: (get dept-id proposal),
        amount: approved-amount,
        allocated-by: tx-sender,
        allocated-at: stacks-block-height,
        purpose: (get title proposal),
        fiscal-year: (var-get current-fiscal-year)
      }
    )
    
    (var-set allocation-counter next-allocation-id)
    (ok approved-amount)
  )
)

;; Record department spending
(define-public (record-spending (dept-id uint) (amount uint) (purpose (string-ascii 200)))
  (let (
    (dept-data (unwrap! (map-get? departments { dept-id: dept-id }) ERR_INVALID_DEPARTMENT))
  )
    (asserts! (or (is-eq tx-sender (get head dept-data))
                  (is-eq tx-sender (var-get contract-admin))) ERR_NOT_AUTHORIZED)
    (asserts! (>= (get total-allocated dept-data) (+ (get total-spent dept-data) amount)) ERR_INSUFFICIENT_FUNDS)
    
    (map-set departments
      { dept-id: dept-id }
      (merge dept-data {
        total-spent: (+ (get total-spent dept-data) amount)
      })
    )
    
    (ok amount)
  )
)

;; Update performance metrics for a department
(define-public (update-performance (dept-id uint)
                                 (allocated uint)
                                 (spent uint)
                                 (projects-completed uint)
                                 (projects-failed uint)
                                 (citizen-satisfaction uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-department dept-id) ERR_INVALID_DEPARTMENT)
    (asserts! (and (>= citizen-satisfaction MIN_PERFORMANCE_SCORE)
                   (<= citizen-satisfaction MAX_PERFORMANCE_SCORE)) ERR_INVALID_SCORE)
    
    (map-set performance-history
      { dept-id: dept-id, year: (var-get current-fiscal-year) }
      {
        allocated: allocated,
        spent: spent,
        efficiency-score: (if (> allocated u0) (/ (* spent u100) allocated) u0),
        projects-completed: projects-completed,
        projects-failed: projects-failed,
        citizen-satisfaction: citizen-satisfaction
      }
    )
    
    (update-performance-score dept-id)
    (ok true)
  )
)

;; Read-only functions for querying data

(define-read-only (get-department (dept-id uint))
  (map-get? departments { dept-id: dept-id })
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? budget-proposals { proposal-id: proposal-id })
)

(define-read-only (get-ai-recommendation (dept-id uint))
  (map-get? ai-recommendations { dept-id: dept-id, fiscal-year: (var-get current-fiscal-year) })
)

(define-read-only (get-budget-status)
  {
    total-budget: (var-get total-budget),
    allocated-budget: (var-get allocated-budget),
    available-budget: (get-available-budget),
    current-fiscal-year: (var-get current-fiscal-year)
  }
)

(define-read-only (get-department-by-name (name (string-ascii 50)))
  (match (map-get? department-names { name: name })
    dept-info (map-get? departments { dept-id: (get dept-id dept-info) })
    none
  )
)

(define-read-only (get-performance-history (dept-id uint) (year uint))
  (map-get? performance-history { dept-id: dept-id, year: year })
)

(define-read-only (get-allocation-history (allocation-id uint))
  (map-get? allocation-history { allocation-id: allocation-id })
)

