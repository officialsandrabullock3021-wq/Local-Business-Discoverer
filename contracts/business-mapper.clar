;; Business Mapper Contract
;; Hyperlocal commerce platform for service cataloging, availability tracking, and quality scoring

;; Error constants
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_ALREADY_EXISTS (err u409))

;; Service category constants
(define-constant CATEGORY_FOOD u1)
(define-constant CATEGORY_RETAIL u2)
(define-constant CATEGORY_SERVICES u3)
(define-constant CATEGORY_HEALTH u4)
(define-constant CATEGORY_AUTOMOTIVE u5)
(define-constant CATEGORY_HOME u6)
(define-constant CATEGORY_BEAUTY u7)
(define-constant CATEGORY_ENTERTAINMENT u8)

;; Quality scoring tiers
(define-constant TIER_BRONZE u1)
(define-constant TIER_SILVER u2)
(define-constant TIER_GOLD u3)
(define-constant TIER_PLATINUM u4)

;; Data Variables
(define-data-var contract-active bool true)
(define-data-var total-businesses uint u0)
(define-data-var total-reviews uint u0)

;; Data Maps

;; Business profiles with comprehensive information
(define-map businesses
    { business-id: uint }
    {
        owner: principal,
        name: (string-ascii 100),
        description: (string-ascii 500),
        category: uint,
        location: (string-ascii 200),
        contact: (string-ascii 100),
        specializations: (list 10 (string-ascii 50)),
        operating-hours: (string-ascii 200),
        created-at: uint,
        active: bool
    }
)

;; Service availability tracking
(define-map service-availability
    { business-id: uint }
    {
        current-capacity: uint,
        max-capacity: uint,
        available-slots: uint,
        next-availability: uint,
        booking-window: uint,
        last-updated: uint
    }
)

;; Quality scoring system
(define-map business-scores
    { business-id: uint }
    {
        total-rating: uint,
        review-count: uint,
        average-rating: uint,
        quality-tier: uint,
        trust-score: uint,
        response-time: uint
    }
)

;; Individual reviews
(define-map reviews
    { business-id: uint, review-id: uint }
    {
        reviewer: principal,
        rating: uint,
        comment: (string-ascii 300),
        service-date: uint,
        verified: bool,
        helpful-votes: uint
    }
)

;; Business metrics tracking
(define-map business-metrics
    { business-id: uint }
    {
        total-bookings: uint,
        completed-services: uint,
        cancellation-rate: uint,
        repeat-customers: uint,
        revenue-tier: uint
    }
)

;; Specialization tags for enhanced discovery
(define-map specialization-index
    { tag: (string-ascii 50) }
    {
        business-list: (list 100 uint),
        tag-popularity: uint
    }
)

;; Public Functions

;; Register a new business
(define-public (register-business (name (string-ascii 100)) (description (string-ascii 500)) 
                                 (category uint) (location (string-ascii 200)) (contact (string-ascii 100))
                                 (specializations (list 10 (string-ascii 50))) (operating-hours (string-ascii 200)))
    (let (
        (business-id (+ (var-get total-businesses) u1))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (> (len name) u0) ERR_INVALID_INPUT)
        (asserts! (is-valid-category category) ERR_INVALID_INPUT)
        
        (map-set businesses
            { business-id: business-id }
            {
                owner: tx-sender,
                name: name,
                description: description,
                category: category,
                location: location,
                contact: contact,
                specializations: specializations,
                operating-hours: operating-hours,
                created-at: stacks-block-height,
                active: true
            }
        )
        
        ;; Initialize service availability
        (map-set service-availability
            { business-id: business-id }
            {
                current-capacity: u0,
                max-capacity: u10,
                available-slots: u10,
                next-availability: stacks-block-height,
                booking-window: u4320, ;; ~1 month
                last-updated: stacks-block-height
            }
        )
        
        ;; Initialize quality scores
        (map-set business-scores
            { business-id: business-id }
            {
                total-rating: u0,
                review-count: u0,
                average-rating: u0,
                quality-tier: TIER_BRONZE,
                trust-score: u50, ;; Starting trust score
                response-time: u24 ;; Hours
            }
        )
        
        ;; Initialize metrics
        (map-set business-metrics
            { business-id: business-id }
            {
                total-bookings: u0,
                completed-services: u0,
                cancellation-rate: u0,
                repeat-customers: u0,
                revenue-tier: u1
            }
        )
        
        (var-set total-businesses business-id)
        (ok business-id)
    )
)

;; Update service availability
(define-public (update-availability (business-id uint) (current-capacity uint) 
                                   (max-capacity uint) (next-availability uint))
    (let (
        (business (unwrap! (map-get? businesses { business-id: business-id }) ERR_NOT_FOUND))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get owner business) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (<= current-capacity max-capacity) ERR_INVALID_INPUT)
        
        (map-set service-availability
            { business-id: business-id }
            {
                current-capacity: current-capacity,
                max-capacity: max-capacity,
                available-slots: (- max-capacity current-capacity),
                next-availability: next-availability,
                booking-window: u4320,
                last-updated: stacks-block-height
            }
        )
        
        (ok true)
    )
)

;; Submit a review
(define-public (submit-review (business-id uint) (rating uint) (comment (string-ascii 300)) (service-date uint))
    (let (
        (business (unwrap! (map-get? businesses { business-id: business-id }) ERR_NOT_FOUND))
        (current-scores (unwrap! (map-get? business-scores { business-id: business-id }) ERR_NOT_FOUND))
        (review-id (+ (get review-count current-scores) u1))
        (new-total-rating (+ (get total-rating current-scores) rating))
        (new-review-count (+ (get review-count current-scores) u1))
        (new-average (/ new-total-rating new-review-count))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (and (>= rating u1) (<= rating u5)) ERR_INVALID_INPUT)
        (asserts! (> (len comment) u0) ERR_INVALID_INPUT)
        
        ;; Store review
        (map-set reviews
            { business-id: business-id, review-id: review-id }
            {
                reviewer: tx-sender,
                rating: rating,
                comment: comment,
                service-date: service-date,
                verified: false, ;; Can be verified later
                helpful-votes: u0
            }
        )
        
        ;; Update business scores
        (map-set business-scores
            { business-id: business-id }
            (merge current-scores {
                total-rating: new-total-rating,
                review-count: new-review-count,
                average-rating: new-average,
                quality-tier: (calculate-quality-tier new-average new-review-count),
                trust-score: (calculate-trust-score new-average new-review-count)
            })
        )
        
        (var-set total-reviews (+ (var-get total-reviews) u1))
        (ok review-id)
    )
)

;; Update business metrics
(define-public (update-business-metrics (business-id uint) (booking-increment uint) 
                                       (completion-increment uint) (cancellation bool))
    (let (
        (business (unwrap! (map-get? businesses { business-id: business-id }) ERR_NOT_FOUND))
        (current-metrics (unwrap! (map-get? business-metrics { business-id: business-id }) ERR_NOT_FOUND))
    )
        (asserts! (is-eq (var-get contract-active) true) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get owner business) tx-sender) ERR_UNAUTHORIZED)
        
        (let (
            (new-bookings (+ (get total-bookings current-metrics) booking-increment))
            (new-completions (+ (get completed-services current-metrics) completion-increment))
            (cancellation-count (if cancellation u1 u0))
            (new-cancellation-rate (if (> new-bookings u0) 
                (/ (* cancellation-count u100) new-bookings) 
                u0))
        )
            (map-set business-metrics
                { business-id: business-id }
                (merge current-metrics {
                    total-bookings: new-bookings,
                    completed-services: new-completions,
                    cancellation-rate: new-cancellation-rate
                })
            )
        )
        
        (ok true)
    )
)

;; Read-only functions

;; Get business profile
(define-read-only (get-business (business-id uint))
    (map-get? businesses { business-id: business-id })
)

;; Get service availability
(define-read-only (get-availability (business-id uint))
    (map-get? service-availability { business-id: business-id })
)

;; Get business scores
(define-read-only (get-business-scores (business-id uint))
    (map-get? business-scores { business-id: business-id })
)

;; Get review
(define-read-only (get-review (business-id uint) (review-id uint))
    (map-get? reviews { business-id: business-id, review-id: review-id })
)

;; Get business metrics
(define-read-only (get-business-metrics (business-id uint))
    (map-get? business-metrics { business-id: business-id })
)

;; Search businesses by category
(define-read-only (get-businesses-by-category (category uint))
    ;; This would be implemented with a more complex indexing system in production
    (ok category)
)

;; Get contract statistics
(define-read-only (get-contract-stats)
    {
        total-businesses: (var-get total-businesses),
        total-reviews: (var-get total-reviews),
        contract-active: (var-get contract-active)
    }
)

;; Private functions

;; Validate business category
(define-private (is-valid-category (category uint))
    (and (>= category CATEGORY_FOOD) (<= category CATEGORY_ENTERTAINMENT))
)

;; Calculate quality tier based on rating and review count
(define-private (calculate-quality-tier (average-rating uint) (review-count uint))
    (if (and (>= average-rating u450) (>= review-count u50)) TIER_PLATINUM
        (if (and (>= average-rating u400) (>= review-count u20)) TIER_GOLD
            (if (and (>= average-rating u350) (>= review-count u10)) TIER_SILVER
                TIER_BRONZE)))
)

;; Calculate trust score
(define-private (calculate-trust-score (average-rating uint) (review-count uint))
    (let (
        (base-trust u50)
        (rating-bonus (/ (* average-rating u10) u100)) ;; Max 50 points from rating
        (review-bonus (if (< (/ review-count u2) u25) (/ review-count u2) u25)) ;; Max 25 points from review count
        (total-score (+ base-trust rating-bonus review-bonus))
    )
        (if (> total-score u100) u100 total-score)
    )
)

;; title: business-mapper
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

