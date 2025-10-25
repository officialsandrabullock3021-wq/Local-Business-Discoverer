;; Match Facilitator Contract
;; Need-to-service matching, loyalty programs, events, and referral networking

;; Error constants
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_ALREADY_EXISTS (err u409))
(define-constant ERR_INSUFFICIENT_BALANCE (err u402))

;; Match status constants
(define-constant STATUS_PENDING u1)
(define-constant STATUS_MATCHED u2)
(define-constant STATUS_COMPLETED u3)
(define-constant STATUS_CANCELLED u4)

;; Loyalty tier constants
(define-constant LOYALTY_BRONZE u1)
(define-constant LOYALTY_SILVER u2)
(define-constant LOYALTY_GOLD u3)
(define-constant LOYALTY_PLATINUM u4)

;; Event type constants
(define-constant EVENT_PROMOTION u1)
(define-constant EVENT_COMMUNITY u2)
(define-constant EVENT_SEASONAL u3)
(define-constant EVENT_GRAND_OPENING u4)

;; Data Variables
(define-data-var contract-active bool true)
(define-data-var total-matches uint u0)
(define-data-var total-customers uint u0)
(define-data-var total-events uint u0)
(define-data-var total-referrals uint u0)

;; Data Maps

;; Customer service needs
(define-map service-requests
    { request-id: uint }
    {
        customer: principal,
        service-type: (string-ascii 100),
        description: (string-ascii 500),
        location: (string-ascii 200),
        budget-range: uint,
        urgency-level: uint,
        preferred-time: uint,
        status: uint,
        created-at: uint
    }
)

;; Service matches
(define-map service-matches
    { match-id: uint }
    {
        request-id: uint,
        business-id: uint,
        customer: principal,
        match-score: uint,
        estimated-cost: uint,
        proposed-time: uint,
        status: uint,
        created-at: uint,
        completed-at: uint
    }
)

;; Customer loyalty profiles
(define-map loyalty-profiles
    { customer: principal }
    {
        total-points: uint,
        tier: uint,
        total-spent: uint,
        services-used: uint,
        favorite-categories: (list 5 uint),
        last-activity: uint,
        referral-points: uint
    }
)

;; Business loyalty programs
(define-map loyalty-programs
    { business-id: uint }
    {
        points-per-dollar: uint,
        tier-thresholds: (list 4 uint),
        tier-benefits: (list 4 (string-ascii 100)),
        redemption-options: (list 10 (string-ascii 100)),
        program-active: bool
    }
)

;; Community events
(define-map community-events
    { event-id: uint }
    {
        organizer: principal,
        business-id: uint,
        title: (string-ascii 100),
        description: (string-ascii 500),
        event-type: uint,
        location: (string-ascii 200),
        start-time: uint,
        end-time: uint,
        max-participants: uint,
        current-participants: uint,
        registration-required: bool
    }
)

;; Event registrations
(define-map event-registrations
    { event-id: uint, participant: principal }
    {
        registration-time: uint,
        attendance-confirmed: bool,
        feedback-provided: bool
    }
)

;; Referral network
(define-map referrals
    { referral-id: uint }
    {
        referrer: principal,
        referee: principal,
        business-id: uint,
        service-completed: bool,
        referrer-reward: uint,
        referee-reward: uint,
        created-at: uint,
        completed-at: uint
    }
)

;; Match preferences
(define-map customer-preferences
    { customer: principal }
    {
        preferred-categories: (list 8 uint),
        max-distance: uint,
        price-sensitivity: uint,
        quality-threshold: uint,
        communication-preference: uint
    }
)

;; Public Functions

;; Submit a service request
(define-public (submit-service-request (service-type (string-ascii 100)) (description (string-ascii 500))
                                      (location (string-ascii 200)) (budget-range uint) 
                                      (urgency-level uint) (preferred-time uint))
    (let (
        (request-id (+ (var-get total-matches) u1))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (> (len service-type) u0) ERR_INVALID_INPUT)
        (asserts! (and (>= urgency-level u1) (<= urgency-level u5)) ERR_INVALID_INPUT)
        
        (map-set service-requests
            { request-id: request-id }
            {
                customer: tx-sender,
                service-type: service-type,
                description: description,
                location: location,
                budget-range: budget-range,
                urgency-level: urgency-level,
                preferred-time: preferred-time,
                status: STATUS_PENDING,
                created-at: stacks-block-height
            }
        )
        
        ;; Initialize customer if first request
        (if (is-none (map-get? loyalty-profiles { customer: tx-sender }))
            (map-set loyalty-profiles
                { customer: tx-sender }
                {
                    total-points: u0,
                    tier: LOYALTY_BRONZE,
                    total-spent: u0,
                    services-used: u0,
                    favorite-categories: (list),
                    last-activity: stacks-block-height,
                    referral-points: u0
                }
            )
            true
        )
        
        (var-set total-matches request-id)
        (ok request-id)
    )
)

;; Create a service match
(define-public (create-match (request-id uint) (business-id uint) (match-score uint) 
                            (estimated-cost uint) (proposed-time uint))
    (let (
        (request (unwrap! (map-get? service-requests { request-id: request-id }) ERR_NOT_FOUND))
        (match-id (+ (var-get total-matches) u1))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status request) STATUS_PENDING) ERR_INVALID_INPUT)
        (asserts! (and (>= match-score u1) (<= match-score u100)) ERR_INVALID_INPUT)
        
        (map-set service-matches
            { match-id: match-id }
            {
                request-id: request-id,
                business-id: business-id,
                customer: (get customer request),
                match-score: match-score,
                estimated-cost: estimated-cost,
                proposed-time: proposed-time,
                status: STATUS_MATCHED,
                created-at: stacks-block-height,
                completed-at: u0
            }
        )
        
        ;; Update request status
        (map-set service-requests
            { request-id: request-id }
            (merge request { status: STATUS_MATCHED })
        )
        
        (ok match-id)
    )
)

;; Complete a service and award loyalty points
(define-public (complete-service (match-id uint) (actual-cost uint) (satisfaction-rating uint))
    (let (
        (match (unwrap! (map-get? service-matches { match-id: match-id }) ERR_NOT_FOUND))
        (customer-profile (unwrap! (map-get? loyalty-profiles { customer: (get customer match) }) ERR_NOT_FOUND))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status match) STATUS_MATCHED) ERR_INVALID_INPUT)
        (asserts! (and (>= satisfaction-rating u1) (<= satisfaction-rating u5)) ERR_INVALID_INPUT)
        
        (let (
            (points-earned (calculate-loyalty-points actual-cost satisfaction-rating))
            (new-total-points (+ (get total-points customer-profile) points-earned))
            (new-total-spent (+ (get total-spent customer-profile) actual-cost))
            (new-services-used (+ (get services-used customer-profile) u1))
            (new-tier (calculate-loyalty-tier new-total-points new-services-used))
        )
            ;; Update match status
            (map-set service-matches
                { match-id: match-id }
                (merge match {
                    status: STATUS_COMPLETED,
                    completed-at: stacks-block-height
                })
            )
            
            ;; Update customer loyalty profile
            (map-set loyalty-profiles
                { customer: (get customer match) }
                (merge customer-profile {
                    total-points: new-total-points,
                    tier: new-tier,
                    total-spent: new-total-spent,
                    services-used: new-services-used,
                    last-activity: stacks-block-height
                })
            )
            
            (ok points-earned)
        )
    )
)

;; Create community event
(define-public (create-event (business-id uint) (title (string-ascii 100)) (description (string-ascii 500))
                            (event-type uint) (location (string-ascii 200)) 
                            (start-time uint) (end-time uint) (max-participants uint))
    (let (
        (event-id (+ (var-get total-events) u1))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (> (len title) u0) ERR_INVALID_INPUT)
        (asserts! (is-valid-event-type event-type) ERR_INVALID_INPUT)
        (asserts! (> end-time start-time) ERR_INVALID_INPUT)
        
        (map-set community-events
            { event-id: event-id }
            {
                organizer: tx-sender,
                business-id: business-id,
                title: title,
                description: description,
                event-type: event-type,
                location: location,
                start-time: start-time,
                end-time: end-time,
                max-participants: max-participants,
                current-participants: u0,
                registration-required: true
            }
        )
        
        (var-set total-events event-id)
        (ok event-id)
    )
)

;; Register for event
(define-public (register-for-event (event-id uint))
    (let (
        (event (unwrap! (map-get? community-events { event-id: event-id }) ERR_NOT_FOUND))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (< (get current-participants event) (get max-participants event)) ERR_INVALID_INPUT)
        (asserts! (is-none (map-get? event-registrations { event-id: event-id, participant: tx-sender })) ERR_ALREADY_EXISTS)
        
        (map-set event-registrations
            { event-id: event-id, participant: tx-sender }
            {
                registration-time: stacks-block-height,
                attendance-confirmed: false,
                feedback-provided: false
            }
        )
        
        ;; Update event participant count
        (map-set community-events
            { event-id: event-id }
            (merge event {
                current-participants: (+ (get current-participants event) u1)
            })
        )
        
        (ok true)
    )
)

;; Create referral
(define-public (create-referral (referee principal) (business-id uint))
    (let (
        (referral-id (+ (var-get total-referrals) u1))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (not (is-eq tx-sender referee)) ERR_INVALID_INPUT)
        
        (map-set referrals
            { referral-id: referral-id }
            {
                referrer: tx-sender,
                referee: referee,
                business-id: business-id,
                service-completed: false,
                referrer-reward: u0,
                referee-reward: u0,
                created-at: stacks-block-height,
                completed-at: u0
            }
        )
        
        (var-set total-referrals referral-id)
        (ok referral-id)
    )
)

;; Read-only functions

;; Get service request
(define-read-only (get-service-request (request-id uint))
    (map-get? service-requests { request-id: request-id })
)

;; Get service match
(define-read-only (get-service-match (match-id uint))
    (map-get? service-matches { match-id: match-id })
)

;; Get loyalty profile
(define-read-only (get-loyalty-profile (customer principal))
    (map-get? loyalty-profiles { customer: customer })
)

;; Get community event
(define-read-only (get-community-event (event-id uint))
    (map-get? community-events { event-id: event-id })
)

;; Get referral
(define-read-only (get-referral (referral-id uint))
    (map-get? referrals { referral-id: referral-id })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
    {
        total-matches: (var-get total-matches),
        total-customers: (var-get total-customers),
        total-events: (var-get total-events),
        total-referrals: (var-get total-referrals),
        contract-active: (var-get contract-active)
    }
)

;; Private functions

;; Calculate loyalty points based on spending and satisfaction
(define-private (calculate-loyalty-points (amount-spent uint) (satisfaction uint))
    (let (
        (base-points (/ amount-spent u100)) ;; 1 point per $1
        (satisfaction-bonus (if (>= satisfaction u4) u5 u0))
    )
        (+ base-points satisfaction-bonus)
    )
)

;; Calculate loyalty tier
(define-private (calculate-loyalty-tier (total-points uint) (services-used uint))
    (if (and (>= total-points u1000) (>= services-used u20)) LOYALTY_PLATINUM
        (if (and (>= total-points u500) (>= services-used u10)) LOYALTY_GOLD
            (if (and (>= total-points u200) (>= services-used u5)) LOYALTY_SILVER
                LOYALTY_BRONZE)))
)

;; Validate event type
(define-private (is-valid-event-type (event-type uint))
    (and (>= event-type EVENT_PROMOTION) (<= event-type EVENT_GRAND_OPENING))
)

;; Calculate match score (simplified)
(define-private (calculate-match-score (request-id uint) (business-id uint))
    ;; This would use complex algorithms in production
    ;; For now, return a base score
    u75
)

;; title: match-facilitator
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

