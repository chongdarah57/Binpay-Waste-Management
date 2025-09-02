;; Carbon Credit Rewards System
;; Tracks environmental impact and rewards waste collectors with carbon credits

(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_AMOUNT (err u200))
(define-constant ERR_INSUFFICIENT_CREDITS (err u201))
(define-constant ERR_INVALID_WASTE_TYPE (err u202))
(define-constant ERR_ALREADY_CLAIMED (err u203))

;; Waste type constants for carbon calculations
(define-constant WASTE_TYPE_ORGANIC u0)
(define-constant WASTE_TYPE_RECYCLABLE u1)  
(define-constant WASTE_TYPE_GENERAL u2)
(define-constant WASTE_TYPE_HAZARDOUS u3)

;; Carbon credit rates per kg of waste (in micro-credits)
(define-constant ORGANIC_CREDIT_RATE u100)      ;; 0.0001 credits per kg
(define-constant RECYCLABLE_CREDIT_RATE u200)   ;; 0.0002 credits per kg  
(define-constant GENERAL_CREDIT_RATE u50)       ;; 0.00005 credits per kg
(define-constant HAZARDOUS_CREDIT_RATE u300)    ;; 0.0003 credits per kg

(define-data-var total-credits-issued uint u0)
(define-data-var credit-exchange-rate uint u1000) ;; micro-STX per micro-credit

;; Track carbon credits for collectors
(define-map collector-credits
  principal
  {
    total-credits: uint,
    pending-credits: uint,
    redeemed-credits: uint,
    co2-savings-kg: uint,
    total-waste-processed: uint,
    environmental-tier: uint
  }
)

;; Record environmental impact per job
(define-map job-environmental-impact
  uint
  {
    collector: principal,
    waste-type: uint,
    waste-weight-kg: uint,
    co2-saved: uint,
    credits-earned: uint,
    verified: bool,
    claimed: bool
  }
)

;; Carbon credit marketplace orders
(define-map credit-orders
  { order-id: uint }
  {
    seller: principal,
    buyer: (optional principal),
    credits-amount: uint,
    price-per-credit: uint,
    total-price: uint,
    active: bool,
    created-at: uint,
    completed-at: (optional uint)
  }
)

(define-data-var order-counter uint u0)

;; Environmental tier thresholds
(define-map environmental-tiers
  uint
  {
    min-credits: uint,
    min-co2-savings: uint,
    tier-name: (string-ascii 20),
    bonus-multiplier: uint
  }
)

;; Record environmental impact for completed job
(define-public (record-environmental-impact (job-id uint) (waste-type uint) (waste-weight-kg uint))
  (let
    (
      (job (unwrap! (contract-call? .Binpay get-job job-id) ERR_NOT_FOUND))
      (collector (unwrap! (get collector job) ERR_NOT_FOUND))
      (co2-saved (calculate-co2-savings waste-type waste-weight-kg))
      (credits-earned (calculate-credits-earned waste-type waste-weight-kg))
    )
    (asserts! (is-eq tx-sender (get property-owner job)) ERR_UNAUTHORIZED)
    (asserts! (<= waste-type WASTE_TYPE_HAZARDOUS) ERR_INVALID_WASTE_TYPE)
    (asserts! (> waste-weight-kg u0) ERR_INVALID_AMOUNT)
    (asserts! (is-eq (get status job) u3) ERR_UNAUTHORIZED) ;; must be verified
    
    ;; Record impact data
    (map-set job-environmental-impact
      job-id
      {
        collector: collector,
        waste-type: waste-type,
        waste-weight-kg: waste-weight-kg,
        co2-saved: co2-saved,
        credits-earned: credits-earned,
        verified: true,
        claimed: false
      }
    )
    
    ;; Update collector's environmental stats
    (let
      (
        (current-stats (default-to
          { total-credits: u0, pending-credits: u0, redeemed-credits: u0, co2-savings-kg: u0, total-waste-processed: u0, environmental-tier: u0 }
          (map-get? collector-credits collector)
        ))
      )
      (map-set collector-credits
        collector
        (merge current-stats {
          pending-credits: (+ (get pending-credits current-stats) credits-earned),
          co2-savings-kg: (+ (get co2-savings-kg current-stats) co2-saved),
          total-waste-processed: (+ (get total-waste-processed current-stats) waste-weight-kg),
          environmental-tier: (calculate-environmental-tier 
                               (+ (get total-credits current-stats) (get pending-credits current-stats) credits-earned)
                               (+ (get co2-savings-kg current-stats) co2-saved))
        })
      )
    )
    (ok credits-earned)
  )
)

;; Claim pending credits
(define-public (claim-credits (job-id uint))
  (let
    (
      (impact (unwrap! (map-get? job-environmental-impact job-id) ERR_NOT_FOUND))
      (collector-stats (unwrap! (map-get? collector-credits (get collector impact)) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get collector impact)) ERR_UNAUTHORIZED)
    (asserts! (get verified impact) ERR_UNAUTHORIZED)
    (asserts! (not (get claimed impact)) ERR_ALREADY_CLAIMED)
    
    ;; Mark as claimed
    (map-set job-environmental-impact
      job-id
      (merge impact { claimed: true })
    )
    
    ;; Transfer pending to total credits
    (map-set collector-credits
      tx-sender
      (merge collector-stats {
        total-credits: (+ (get total-credits collector-stats) (get credits-earned impact)),
        pending-credits: (- (get pending-credits collector-stats) (get credits-earned impact))
      })
    )
    
    ;; Update total issued
    (var-set total-credits-issued (+ (var-get total-credits-issued) (get credits-earned impact)))
    (ok (get credits-earned impact))
  )
)

;; Create sell order in carbon credit marketplace
(define-public (create-sell-order (credits-amount uint) (price-per-credit uint))
  (let
    (
      (order-id (+ (var-get order-counter) u1))
      (total-price (* credits-amount price-per-credit))
      (collector-stats (unwrap! (map-get? collector-credits tx-sender) ERR_NOT_FOUND))
    )
    (asserts! (>= (get total-credits collector-stats) credits-amount) ERR_INSUFFICIENT_CREDITS)
    (asserts! (> credits-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> price-per-credit u0) ERR_INVALID_AMOUNT)
    
    ;; Lock credits by reducing available balance
    (map-set collector-credits
      tx-sender
      (merge collector-stats { total-credits: (- (get total-credits collector-stats) credits-amount) })
    )
    
    ;; Create order
    (map-set credit-orders
      { order-id: order-id }
      {
        seller: tx-sender,
        buyer: none,
        credits-amount: credits-amount,
        price-per-credit: price-per-credit,
        total-price: total-price,
        active: true,
        created-at: stacks-block-height,
        completed-at: none
      }
    )
    
    (var-set order-counter order-id)
    (ok order-id)
  )
)

;; Buy carbon credits from marketplace
(define-public (buy-credits (order-id uint))
  (let
    (
      (order (unwrap! (map-get? credit-orders { order-id: order-id }) ERR_NOT_FOUND))
      (buyer-stats (default-to
        { total-credits: u0, pending-credits: u0, redeemed-credits: u0, co2-savings-kg: u0, total-waste-processed: u0, environmental-tier: u0 }
        (map-get? collector-credits tx-sender)
      ))
    )
    (asserts! (get active order) ERR_NOT_FOUND)
    (asserts! (not (is-eq tx-sender (get seller order))) ERR_UNAUTHORIZED)
    (asserts! (>= (stx-get-balance tx-sender) (get total-price order)) ERR_INSUFFICIENT_CREDITS)
    
    ;; Transfer payment to seller
    (try! (stx-transfer? (get total-price order) tx-sender (get seller order)))
    
    ;; Transfer credits to buyer
    (map-set collector-credits
      tx-sender
      (merge buyer-stats { total-credits: (+ (get total-credits buyer-stats) (get credits-amount order)) })
    )
    
    ;; Complete order
    (map-set credit-orders
      { order-id: order-id }
      (merge order {
        buyer: (some tx-sender),
        active: false,
        completed-at: (some stacks-block-height)
      })
    )
    
    (ok (get credits-amount order))
  )
)

;; Calculate CO2 savings based on waste type and weight
(define-private (calculate-co2-savings (waste-type uint) (weight-kg uint))
  (let
    (
      (co2-factor (if (is-eq waste-type WASTE_TYPE_ORGANIC) u2500        ;; 2.5kg CO2/kg
                    (if (is-eq waste-type WASTE_TYPE_RECYCLABLE) u3000   ;; 3.0kg CO2/kg
                      (if (is-eq waste-type WASTE_TYPE_GENERAL) u1000    ;; 1.0kg CO2/kg
                        u5000))))                                        ;; 5.0kg CO2/kg for hazardous
    )
    (/ (* weight-kg co2-factor) u1000) ;; Convert to grams
  )
)

;; Calculate credits earned based on waste type and weight
(define-private (calculate-credits-earned (waste-type uint) (weight-kg uint))
  (let
    (
      (rate (if (is-eq waste-type WASTE_TYPE_ORGANIC) ORGANIC_CREDIT_RATE
              (if (is-eq waste-type WASTE_TYPE_RECYCLABLE) RECYCLABLE_CREDIT_RATE
                (if (is-eq waste-type WASTE_TYPE_GENERAL) GENERAL_CREDIT_RATE
                  HAZARDOUS_CREDIT_RATE))))
    )
    (* weight-kg rate)
  )
)

;; Determine environmental tier based on total credits and CO2 savings
(define-private (calculate-environmental-tier (total-credits uint) (co2-savings uint))
  (if (and (>= total-credits u100000) (>= co2-savings u50000)) u3      ;; Eco Champion
    (if (and (>= total-credits u50000) (>= co2-savings u25000)) u2     ;; Green Guardian  
      (if (and (>= total-credits u10000) (>= co2-savings u5000)) u1    ;; Earth Helper
        u0)))                                                          ;; Eco Starter
)

;; Initialize environmental tier system
(define-public (setup-environmental-tiers)
  (begin
    (map-set environmental-tiers u0 {
      min-credits: u0,
      min-co2-savings: u0,
      tier-name: "Eco Starter",
      bonus-multiplier: u100
    })
    (map-set environmental-tiers u1 {
      min-credits: u10000,
      min-co2-savings: u5000,
      tier-name: "Earth Helper",
      bonus-multiplier: u110
    })
    (map-set environmental-tiers u2 {
      min-credits: u50000,
      min-co2-savings: u25000,
      tier-name: "Green Guardian",
      bonus-multiplier: u125
    })
    (map-set environmental-tiers u3 {
      min-credits: u100000,
      min-co2-savings: u50000,
      tier-name: "Eco Champion",
      bonus-multiplier: u150
    })
    (ok true)
  )
)

;; Get collector's environmental stats
(define-read-only (get-collector-environmental-stats (collector principal))
  (map-get? collector-credits collector)
)

;; Get job environmental impact
(define-read-only (get-job-environmental-impact (job-id uint))
  (map-get? job-environmental-impact job-id)
)

;; Get carbon credit order
(define-read-only (get-credit-order (order-id uint))
  (map-get? credit-orders { order-id: order-id })
)

;; Get environmental tier info
(define-read-only (get-environmental-tier-info (tier uint))
  (map-get? environmental-tiers tier)
)

;; Get total credits issued
(define-read-only (get-total-credits-issued)
  (var-get total-credits-issued)
)

;; Get current exchange rate
(define-read-only (get-credit-exchange-rate)
  (var-get credit-exchange-rate)
)

;; Get waste type name
(define-read-only (get-waste-type-name (waste-type uint))
  (if (is-eq waste-type WASTE_TYPE_ORGANIC) "Organic"
    (if (is-eq waste-type WASTE_TYPE_RECYCLABLE) "Recyclable"
      (if (is-eq waste-type WASTE_TYPE_GENERAL) "General"
        "Hazardous")))
)

;; Calculate potential credits for waste amount
(define-read-only (calculate-potential-credits (waste-type uint) (weight-kg uint))
  (if (<= waste-type WASTE_TYPE_HAZARDOUS)
      (some (calculate-credits-earned waste-type weight-kg))
      none)
)

;; Get order counter
(define-read-only (get-order-counter)
  (var-get order-counter)
)
