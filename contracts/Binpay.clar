(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_INVALID_STATUS (err u104))
(define-constant ERR_INSUFFICIENT_BALANCE (err u105))
(define-constant ERR_JOB_NOT_AVAILABLE (err u106))
(define-constant ERR_NOT_ASSIGNED (err u107))
(define-constant ERR_ALREADY_COMPLETED (err u108))

(define-constant JOB_STATUS_OPEN u0)
(define-constant JOB_STATUS_ASSIGNED u1)
(define-constant JOB_STATUS_COMPLETED u2)
(define-constant JOB_STATUS_VERIFIED u3)
(define-constant JOB_STATUS_PAID u4)

(define-constant USER_TYPE_PROPERTY_OWNER u0)
(define-constant USER_TYPE_COLLECTOR u1)

(define-data-var job-counter uint u0)
(define-data-var platform-fee-rate uint u250)

(define-map users
  principal
  {
    user-type: uint,
    reputation: uint,
    total-jobs: uint,
    active: bool
  }
)

(define-map jobs
  uint
  {
    property-owner: principal,
    collector: (optional principal),
    amount: uint,
    location: (string-ascii 100),
    description: (string-ascii 200),
    status: uint,
    created-at: uint,
    assigned-at: (optional uint),
    completed-at: (optional uint),
    verified-at: (optional uint)
  }
)

(define-map job-payments
  uint
  {
    total-amount: uint,
    platform-fee: uint,
    collector-payment: uint,
    escrow-released: bool
  }
)

(define-map user-balances
  principal
  uint
)

(define-data-var platform-balance uint u0)

(define-read-only (get-user (user principal))
  (map-get? users user)
)

(define-read-only (get-job (job-id uint))
  (map-get? jobs job-id)
)

(define-read-only (get-job-payment (job-id uint))
  (map-get? job-payments job-id)
)

(define-read-only (get-user-balance (user principal))
  (default-to u0 (map-get? user-balances user))
)

(define-read-only (get-platform-balance)
  (var-get platform-balance)
)

(define-read-only (get-platform-fee-rate)
  (var-get platform-fee-rate)
)

(define-read-only (get-job-counter)
  (var-get job-counter)
)

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-rate)) u10000)
)

(define-public (register-user (user-type uint))
  (begin
    (asserts! (or (is-eq user-type USER_TYPE_PROPERTY_OWNER) 
                  (is-eq user-type USER_TYPE_COLLECTOR)) ERR_INVALID_STATUS)
    (asserts! (is-none (map-get? users tx-sender)) ERR_ALREADY_EXISTS)
    (map-set users tx-sender {
      user-type: user-type,
      reputation: u100,
      total-jobs: u0,
      active: true
    })
    (ok true)
  )
)

(define-public (create-job (amount uint) (location (string-ascii 100)) (description (string-ascii 200)))
  (let (
    (job-id (+ (var-get job-counter) u1))
    (user-info (unwrap! (map-get? users tx-sender) ERR_NOT_FOUND))
    (platform-fee (calculate-platform-fee amount))
    (total-payment (+ amount platform-fee))
  )
    (asserts! (is-eq (get user-type user-info) USER_TYPE_PROPERTY_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= (stx-get-balance tx-sender) total-payment) ERR_INSUFFICIENT_BALANCE)
    
    (try! (stx-transfer? total-payment tx-sender (as-contract tx-sender)))
    
    (map-set jobs job-id {
      property-owner: tx-sender,
      collector: none,
      amount: amount,
      location: location,
      description: description,
      status: JOB_STATUS_OPEN,
      created-at: stacks-block-height,
      assigned-at: none,
      completed-at: none,
      verified-at: none
    })
    
    (map-set job-payments job-id {
      total-amount: total-payment,
      platform-fee: platform-fee,
      collector-payment: amount,
      escrow-released: false
    })
    
    (var-set job-counter job-id)
    (ok job-id)
  )
)

(define-public (accept-job (job-id uint))
  (let (
    (job (unwrap! (map-get? jobs job-id) ERR_NOT_FOUND))
    (user-info (unwrap! (map-get? users tx-sender) ERR_NOT_FOUND))
  )
    (asserts! (is-eq (get user-type user-info) USER_TYPE_COLLECTOR) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status job) JOB_STATUS_OPEN) ERR_JOB_NOT_AVAILABLE)
    (asserts! (get active user-info) ERR_UNAUTHORIZED)
    
    (map-set jobs job-id (merge job {
      collector: (some tx-sender),
      status: JOB_STATUS_ASSIGNED,
      assigned-at: (some stacks-block-height)
    }))
    
    (ok true)
  )
)

(define-public (complete-job (job-id uint))
  (let (
    (job (unwrap! (map-get? jobs job-id) ERR_NOT_FOUND))
  )
    (asserts! (is-eq (some tx-sender) (get collector job)) ERR_NOT_ASSIGNED)
    (asserts! (is-eq (get status job) JOB_STATUS_ASSIGNED) ERR_INVALID_STATUS)
    
    (map-set jobs job-id (merge job {
      status: JOB_STATUS_COMPLETED,
      completed-at: (some stacks-block-height)
    }))
    
    (ok true)
  )
)

(define-public (verify-job (job-id uint))
  (let (
    (job (unwrap! (map-get? jobs job-id) ERR_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get property-owner job)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status job) JOB_STATUS_COMPLETED) ERR_INVALID_STATUS)
    
    (map-set jobs job-id (merge job {
      status: JOB_STATUS_VERIFIED,
      verified-at: (some stacks-block-height)
    }))

    ;; TODO: Implement payment release logic
    
    ;; (try! (release-payment job-id))
    (ok true)
  )
)



(define-private (min (a uint) (b uint))
  (if (< a b) a b)
)

(define-private (update-user-stats (property-owner principal) (collector principal))
  (let (
    (owner-stats (unwrap! (map-get? users property-owner) ERR_NOT_FOUND))
    (collector-stats (unwrap! (map-get? users collector) ERR_NOT_FOUND))
  )
    (map-set users property-owner (merge owner-stats {
      total-jobs: (+ (get total-jobs owner-stats) u1),
      reputation: (min u1000 (+ (get reputation owner-stats) u5))
    }))
    
    (map-set users collector (merge collector-stats {
      total-jobs: (+ (get total-jobs collector-stats) u1),
      reputation: (min u1000 (+ (get reputation collector-stats) u10))
    }))
    
    (ok true)
  )
)

(define-public (cancel-job (job-id uint))
  (let (
    (job (unwrap! (map-get? jobs job-id) ERR_NOT_FOUND))
    (payment-info (unwrap! (map-get? job-payments job-id) ERR_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get property-owner job)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status job) JOB_STATUS_OPEN) ERR_INVALID_STATUS)
    (asserts! (not (get escrow-released payment-info)) ERR_ALREADY_COMPLETED)
    
    (try! (as-contract (stx-transfer? (get total-amount payment-info) tx-sender (get property-owner job))))
    
    (map-delete jobs job-id)
    (map-delete job-payments job-id)
    
    (ok true)
  )
)

(define-public (withdraw-platform-fees)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (let ((balance (var-get platform-balance)))
      (asserts! (> balance u0) ERR_INSUFFICIENT_BALANCE)
      (try! (as-contract (stx-transfer? balance tx-sender CONTRACT_OWNER)))
      (var-set platform-balance u0)
      (ok balance)
    )
  )
)

(define-public (update-platform-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= new-rate u1000) ERR_INVALID_AMOUNT)
    (var-set platform-fee-rate new-rate)
    (ok true)
  )
)

(define-public (deactivate-user (user principal))
  (let (
    (user-info (unwrap! (map-get? users user) ERR_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set users user (merge user-info { active: false }))
    (ok true)
  )
)

(define-read-only (get-jobs-by-status (status uint))
  (ok status)
)

(define-read-only (get-user-jobs (user principal))
  (ok user)
)
