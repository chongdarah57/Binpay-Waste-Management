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
(define-constant ERR_ROUTE_NOT_FOUND (err u109))
(define-constant ERR_INVALID_ROUTE (err u110))
(define-constant ERR_ROUTE_FULL (err u111))
(define-constant ERR_JOB_ALREADY_IN_ROUTE (err u112))
(define-constant ERR_ROUTE_ACTIVE (err u113))
(define-constant ERR_INVALID_COORDINATES (err u114))

(define-constant JOB_STATUS_OPEN u0)
(define-constant JOB_STATUS_ASSIGNED u1)
(define-constant JOB_STATUS_COMPLETED u2)
(define-constant JOB_STATUS_VERIFIED u3)
(define-constant JOB_STATUS_PAID u4)

(define-constant USER_TYPE_PROPERTY_OWNER u0)
(define-constant USER_TYPE_COLLECTOR u1)

(define-constant ROUTE_STATUS_PLANNED u0)
(define-constant ROUTE_STATUS_ACTIVE u1)
(define-constant ROUTE_STATUS_COMPLETED u2)

(define-constant MAX_JOBS_PER_ROUTE u10)

(define-data-var job-counter uint u0)
(define-data-var route-counter uint u0)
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

(define-map routes
  uint
  {
    collector: principal,
    job-ids: (list 10 uint),
    status: uint,
    created-at: uint,
    started-at: (optional uint),
    completed-at: (optional uint),
    total-distance: uint,
    estimated-duration: uint,
    efficiency-bonus: uint
  }
)

(define-map job-coordinates
  uint
  {
    latitude: int,
    longitude: int
  }
)

(define-map route-performance
  uint
  {
    planned-distance: uint,
    actual-distance: uint,
    planned-duration: uint,
    actual-duration: uint,
    efficiency-score: uint
  }
)

(define-map collector-route-stats
  principal
  {
    total-routes: uint,
    completed-routes: uint,
    avg-efficiency: uint,
    total-bonus-earned: uint
  }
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

(define-read-only (get-route (route-id uint))
  (map-get? routes route-id)
)

(define-read-only (get-route-counter)
  (var-get route-counter)
)

(define-read-only (get-job-coordinates (job-id uint))
  (map-get? job-coordinates job-id)
)

(define-read-only (get-route-performance (route-id uint))
  (map-get? route-performance route-id)
)

(define-read-only (get-collector-route-stats (collector principal))
  (map-get? collector-route-stats collector)
)

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-rate)) u10000)
)

(define-private (calculate-distance (lat1 int) (lon1 int) (lat2 int) (lon2 int))
  (let (
    (dlat (if (> lat2 lat1) (- lat2 lat1) (- lat1 lat2)))
    (dlon (if (> lon2 lon1) (- lon2 lon1) (- lon1 lon2)))
  )
    (+ dlat dlon)
  )
)

(define-private (calculate-route-distance (job-ids (list 10 uint)))
  (fold calculate-distance-between-jobs job-ids u0)
)

(define-private (calculate-distance-between-jobs (job-id uint) (total-distance uint))
  (let (
    (coords (map-get? job-coordinates job-id))
  )
    (match coords
      some-coords total-distance
      total-distance
    )
  )
)

(define-private (calculate-efficiency-bonus (planned-distance uint) (actual-distance uint) (base-amount uint))
  (if (<= actual-distance planned-distance)
    (/ (* base-amount u20) u100)
    u0
  )
)

(define-private (is-job-in-route (job-id uint) (route-id uint))
  (let (
    (route (unwrap! (map-get? routes route-id) false))
  )
    (is-some (index-of? (get job-ids route) job-id))
  )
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

(define-public (set-job-coordinates (job-id uint) (latitude int) (longitude int))
  (let (
    (job (unwrap! (map-get? jobs job-id) ERR_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get property-owner job)) ERR_UNAUTHORIZED)
    (asserts! (and (>= latitude -90000000) (<= latitude 90000000)) ERR_INVALID_COORDINATES)
    (asserts! (and (>= longitude -180000000) (<= longitude 180000000)) ERR_INVALID_COORDINATES)
    (map-set job-coordinates job-id {
      latitude: latitude,
      longitude: longitude
    })
    (ok true)
  )
)

(define-public (create-route (job-ids (list 10 uint)) (estimated-duration uint))
  (let (
    (route-id (+ (var-get route-counter) u1))
    (user-info (unwrap! (map-get? users tx-sender) ERR_NOT_FOUND))
    (total-distance (calculate-route-distance job-ids))
  )
    (asserts! (is-eq (get user-type user-info) USER_TYPE_COLLECTOR) ERR_UNAUTHORIZED)
    (asserts! (get active user-info) ERR_UNAUTHORIZED)
    (asserts! (> (len job-ids) u0) ERR_INVALID_ROUTE)
    (asserts! (<= (len job-ids) MAX_JOBS_PER_ROUTE) ERR_ROUTE_FULL)
    (try! (validate-jobs-for-route job-ids))
    
    (map-set routes route-id {
      collector: tx-sender,
      job-ids: job-ids,
      status: ROUTE_STATUS_PLANNED,
      created-at: stacks-block-height,
      started-at: none,
      completed-at: none,
      total-distance: total-distance,
      estimated-duration: estimated-duration,
      efficiency-bonus: u0
    })
    
    (var-set route-counter route-id)
    (map-set collector-route-stats tx-sender (merge 
      (default-to {
        total-routes: u0,
        completed-routes: u0,
        avg-efficiency: u100,
        total-bonus-earned: u0
      } (map-get? collector-route-stats tx-sender))
      { total-routes: (+ (get total-routes (default-to {
        total-routes: u0,
        completed-routes: u0,
        avg-efficiency: u100,
        total-bonus-earned: u0
      } (map-get? collector-route-stats tx-sender))) u1) }))
    (ok route-id)
  )
)

(define-public (start-route (route-id uint))
  (let (
    (route (unwrap! (map-get? routes route-id) ERR_ROUTE_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get collector route)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status route) ROUTE_STATUS_PLANNED) ERR_INVALID_ROUTE)
    
    (map-set routes route-id (merge route {
      status: ROUTE_STATUS_ACTIVE,
      started-at: (some stacks-block-height)
    }))
    
    (ok true)
  )
)

(define-public (complete-route (route-id uint) (actual-distance uint))
  (let (
    (route (unwrap! (map-get? routes route-id) ERR_ROUTE_NOT_FOUND))
    (planned-distance (get total-distance route))
    (base-bonus-amount u1000000)
    (efficiency-bonus (calculate-efficiency-bonus planned-distance actual-distance base-bonus-amount))
    (actual-duration (- stacks-block-height (unwrap! (get started-at route) ERR_INVALID_ROUTE)))
  )
    (asserts! (is-eq tx-sender (get collector route)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status route) ROUTE_STATUS_ACTIVE) ERR_INVALID_ROUTE)
    (asserts! (> actual-distance u0) ERR_INVALID_AMOUNT)
    
    (map-set routes route-id (merge route {
      status: ROUTE_STATUS_COMPLETED,
      completed-at: (some stacks-block-height),
      efficiency-bonus: efficiency-bonus
    }))
    
    (map-set route-performance route-id {
      planned-distance: planned-distance,
      actual-distance: actual-distance,
      planned-duration: (get estimated-duration route),
      actual-duration: actual-duration,
      efficiency-score: (if (> planned-distance u0) (/ (* actual-distance u100) planned-distance) u100)
    })
    
    (let (
      (current-stats (unwrap! (map-get? collector-route-stats tx-sender) ERR_NOT_FOUND))
    )
      (map-set collector-route-stats tx-sender (merge current-stats {
        completed-routes: (+ (get completed-routes current-stats) u1),
        total-bonus-earned: (+ (get total-bonus-earned current-stats) efficiency-bonus)
      }))
      (ok efficiency-bonus)
    )
  )
)
