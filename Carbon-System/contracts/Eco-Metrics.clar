;; Carbon Credit Verification Platform Smart Contract
;; 
;; A decentralized system that enables landowners to track carbon sequestration on their properties,
;; receive third-party verification from authorized validators, and earn STX token rewards based on
;; verified carbon capture performance. The platform supports multiple ecosystem types with varying
;; bonus multipliers to incentivize environmental conservation efforts.

;; Administrative principal for contract governance
(define-constant contract-owner tx-sender)

;; Error codes for transaction failures
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-LAND-PARCEL-NOT-FOUND (err u101))
(define-constant ERR-LAND-PARCEL-EXISTS (err u102))
(define-constant ERR-INVALID-DATA (err u103))
(define-constant ERR-MEASUREMENT-NOT-FOUND (err u104))
(define-constant ERR-VERIFIER-NOT-APPROVED (err u105))
(define-constant ERR-ALREADY-VERIFIED (err u106))
(define-constant ERR-INSUFFICIENT-BALANCE (err u107))
(define-constant ERR-INVALID-TIMEFRAME (err u108))
(define-constant ERR-CALCULATION-FAILED (err u109))
(define-constant ERR-COORDINATES-OUT-OF-RANGE (err u110))

;; Reward calculation parameters
(define-constant min-sequestration-rate u5)
(define-constant stx-per-carbon-ton u1000)
(define-constant verifier-payment u50)

;; Global state trackers
(define-data-var land-parcel-counter uint u1)
(define-data-var measurement-counter uint u1)
(define-data-var total-carbon-captured uint u0)
(define-data-var reward-pool-balance uint u0)

;; Stores registered land parcels with geographic and ownership data
(define-map land-parcels
    { parcel-id: uint }
    {
        owner: principal,
        latitude: int,
        longitude: int,
        area-hectares: uint,
        ecosystem-type: (string-ascii 50),
        registered-at: uint,
        is-active: bool
    }
)

;; Tracks carbon measurements with verification status
(define-map carbon-measurements
    { measurement-id: uint }
    {
        parcel-id: uint,
        measured-by: principal,
        carbon-per-hectare: uint,
        measured-at: uint,
        method: (string-ascii 100),
        is-verified: bool,
        verified-by: (optional principal),
        verified-at: (optional uint)
    }
)

;; Registry of authorized measurement verifiers
(define-map approved-verifiers
    { verifier: principal }
    {
        is-active: bool,
        verification-count: uint,
        total-earnings: uint
    }
)

;; Time-series carbon data for trend analysis
(define-map carbon-history
    { parcel-id: uint, timestamp: uint }
    { carbon-amount: uint }
)

;; Landowner reward tracking and distribution records
(define-map owner-rewards
    { owner: principal }
    {
        total-earned: uint,
        last-claim: uint,
        pending-amount: uint
    }
)

;; Returns the smaller of two unsigned integers
(define-private (min-value (a uint) (b uint))
    (if (<= a b) a b))

;; Returns the larger of two unsigned integers
(define-private (max-value (a uint) (b uint))
    (if (>= a b) a b))

;; Validates that a string is non-empty and within length limits
(define-private (valid-string? (str (string-ascii 100)) (max-len uint))
    (and (<= (len str) max-len) (> (len str) u0)))

;; Checks if ecosystem type is one of the approved classifications
(define-private (valid-ecosystem? (eco-type (string-ascii 50)))
    (and (valid-string? eco-type u50)
         (or (is-eq eco-type "agricultural")
             (is-eq eco-type "forest")
             (is-eq eco-type "grassland")
             (is-eq eco-type "wetland")
             (is-eq eco-type "mixed"))))

;; Validates measurement methodology against approved methods
(define-private (valid-method? (method-name (string-ascii 100)))
    (and (valid-string? method-name u100)
         (or (is-eq method-name "soil-sampling")
             (is-eq method-name "remote-sensing")
             (is-eq method-name "laboratory-analysis")
             (is-eq method-name "field-measurement")
             (is-eq method-name "drone-survey"))))

;; Checks if a land parcel exists and is currently active
(define-private (parcel-exists-and-active? (id uint))
    (match (map-get? land-parcels { parcel-id: id })
        parcel (and (get is-active parcel) true)
        false))

;; Verifies if a measurement record exists in storage
(define-private (measurement-exists? (id uint))
    (is-some (map-get? carbon-measurements { measurement-id: id })))

;; Validates that a principal address is not the zero address
(define-private (valid-principal? (address principal))
    (not (is-eq address 'ST000000000000000000002AMW42H)))

;; Ensures monetary amounts are positive and within reasonable limits
(define-private (valid-amount? (amount uint))
    (and (> amount u0) (<= amount u1000000000000)))

;; Calculates annual carbon sequestration rate from two measurements
(define-private (calculate-annual-rate (initial-carbon uint) (final-carbon uint) (blocks-elapsed uint))
    (let ((carbon-gain (if (> final-carbon initial-carbon)
                          (- final-carbon initial-carbon)
                          u0)))
        (if (> blocks-elapsed u0)
            (/ (* carbon-gain u365) blocks-elapsed)
            u0)))

;; Validates geographic coordinates are within valid lat/long ranges
(define-private (valid-coordinates? (lat int) (lon int))
    (and (and (>= lat -90000000) (<= lat 90000000))
         (and (>= lon -180000000) (<= lon 180000000))))

;; Registers a new land parcel for carbon tracking eligibility
(define-public (register-land-parcel (lat int) (lon int) (area uint) (eco-type (string-ascii 50)))
    (let ((parcel-id (var-get land-parcel-counter)))
        (asserts! (valid-coordinates? lat lon) ERR-COORDINATES-OUT-OF-RANGE)
        (asserts! (> area u0) ERR-INVALID-DATA)
        (asserts! (<= area u1000000) ERR-INVALID-DATA)
        (asserts! (valid-ecosystem? eco-type) ERR-INVALID-DATA)
        (asserts! (is-none (map-get? land-parcels { parcel-id: parcel-id })) ERR-LAND-PARCEL-EXISTS)
        
        (map-set land-parcels 
            { parcel-id: parcel-id }
            {
                owner: tx-sender,
                latitude: lat,
                longitude: lon,
                area-hectares: area,
                ecosystem-type: eco-type,
                registered-at: block-height,
                is-active: true
            })
        
        (var-set land-parcel-counter (+ parcel-id u1))
        (ok parcel-id)))

;; Records a new carbon measurement for a registered property
(define-public (record-measurement (parcel-id uint) (carbon-amount uint) (method-name (string-ascii 100)))
    (let ((measurement-id (var-get measurement-counter))
          (parcel (unwrap! (map-get? land-parcels { parcel-id: parcel-id }) ERR-LAND-PARCEL-NOT-FOUND)))
        
        (asserts! (parcel-exists-and-active? parcel-id) ERR-LAND-PARCEL-NOT-FOUND)
        (asserts! (valid-method? method-name) ERR-INVALID-DATA)
        (asserts! (is-eq (get owner parcel) tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (get is-active parcel) ERR-LAND-PARCEL-NOT-FOUND)
        (asserts! (> carbon-amount u0) ERR-INVALID-DATA)
        (asserts! (<= carbon-amount u10000) ERR-INVALID-DATA)
        
        (map-set carbon-measurements 
            { measurement-id: measurement-id }
            {
                parcel-id: parcel-id,
                measured-by: tx-sender,
                carbon-per-hectare: carbon-amount,
                measured-at: block-height,
                method: method-name,
                is-verified: false,
                verified-by: none,
                verified-at: none
            })
        
        (map-set carbon-history
            { parcel-id: parcel-id, timestamp: block-height }
            { carbon-amount: carbon-amount })
        
        (var-set measurement-counter (+ measurement-id u1))
        (ok measurement-id)))

;; Grants verification authority to a qualified validator
(define-public (approve-verifier (verifier-address principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (valid-principal? verifier-address) ERR-VERIFIER-NOT-APPROVED)
        (asserts! (not (is-eq verifier-address contract-owner)) ERR-NOT-AUTHORIZED)
        
        (map-set approved-verifiers
            { verifier: verifier-address }
            {
                is-active: true,
                verification-count: u0,
                total-earnings: u0
            })
        (ok true)))

;; Allows authorized verifiers to validate carbon measurements
(define-public (verify-measurement (measurement-id uint))
    (let ((measurement (unwrap! (map-get? carbon-measurements { measurement-id: measurement-id }) ERR-MEASUREMENT-NOT-FOUND))
          (verifier-info (unwrap! (map-get? approved-verifiers { verifier: tx-sender }) ERR-VERIFIER-NOT-APPROVED)))
        
        (asserts! (measurement-exists? measurement-id) ERR-MEASUREMENT-NOT-FOUND)
        (asserts! (get is-active verifier-info) ERR-NOT-AUTHORIZED)
        (asserts! (not (get is-verified measurement)) ERR-ALREADY-VERIFIED)
        (asserts! (not (is-eq (get measured-by measurement) tx-sender)) ERR-NOT-AUTHORIZED)
        
        (map-set carbon-measurements
            { measurement-id: measurement-id }
            (merge measurement {
                is-verified: true,
                verified-by: (some tx-sender),
                verified-at: (some block-height)
            }))
        
        (map-set approved-verifiers
            { verifier: tx-sender }
            (merge verifier-info {
                verification-count: (+ (get verification-count verifier-info) u1),
                total-earnings: (+ (get total-earnings verifier-info) verifier-payment)
            }))
        
        (var-set total-carbon-captured 
                 (+ (var-get total-carbon-captured) (get carbon-per-hectare measurement)))
        
        (ok true)))

;; Finds the earliest verified measurement for reward baseline calculation
(define-private (find-baseline (parcel-id uint))
    (fold check-for-baseline
          (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)
          { parcel-id: parcel-id, earliest-id: u0, earliest-time: u999999999, carbon: u0 }))

;; Helper function to identify baseline measurement during fold operation
(define-private (check-for-baseline 
                 (measurement-id uint) 
                 (acc { parcel-id: uint, earliest-id: uint, earliest-time: uint, carbon: uint }))
    (match (map-get? carbon-measurements { measurement-id: measurement-id })
        measurement
        (if (and (is-eq (get parcel-id measurement) (get parcel-id acc))
                 (get is-verified measurement)
                 (< (get measured-at measurement) (get earliest-time acc)))
            { 
                parcel-id: (get parcel-id acc),
                earliest-id: measurement-id,
                earliest-time: (get measured-at measurement),
                carbon: (get carbon-per-hectare measurement)
            }
            acc)
        acc))

;; Finds the most recent verified measurement for current performance
(define-private (find-latest (parcel-id uint))
    (fold check-for-latest
          (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)
          { parcel-id: parcel-id, latest-id: u0, latest-time: u0, carbon: u0 }))

;; Helper function to identify latest measurement during fold operation
(define-private (check-for-latest 
                 (measurement-id uint) 
                 (acc { parcel-id: uint, latest-id: uint, latest-time: uint, carbon: uint }))
    (match (map-get? carbon-measurements { measurement-id: measurement-id })
        measurement
        (if (and (is-eq (get parcel-id measurement) (get parcel-id acc))
                 (get is-verified measurement)
                 (> (get measured-at measurement) (get latest-time acc)))
            { 
                parcel-id: (get parcel-id acc),
                latest-id: measurement-id,
                latest-time: (get measured-at measurement),
                carbon: (get carbon-per-hectare measurement)
            }
            acc)
        acc))

;; Converts carbon change over time into annualized sequestration rate
(define-private (annualize-sequestration 
                 (initial-carbon uint) 
                 (final-carbon uint) 
                 (start-block uint) 
                 (end-block uint))
    (let ((block-diff (if (> end-block start-block) 
                               (- end-block start-block) 
                               u0))
          (years-elapsed (if (> block-diff u0)
                              (/ block-diff u52560)
                              u1)))
        (if (and (> years-elapsed u0) (> final-carbon initial-carbon))
            (/ (- final-carbon initial-carbon) years-elapsed)
            u0)))

;; Calculates quality bonus based on tracking duration and data consistency
(define-private (quality-score (parcel-id uint))
    (let ((parcel (unwrap-panic (map-get? land-parcels { parcel-id: parcel-id })))
          (registration-block (get registered-at parcel))
          (duration (- block-height registration-block))
          (duration-bonus (min-value u25 (/ duration u5256))))
        (+ u100 duration-bonus)))

;; Counts verified measurements for a specific property
(define-private (count-verified (parcel-id uint))
    (fold count-measurement 
          (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)
          { parcel-id: parcel-id, count: u0 }))

;; Helper to increment count when measurement belongs to parcel and is verified
(define-private (count-measurement 
                 (measurement-id uint) 
                 (acc { parcel-id: uint, count: uint }))
    (match (map-get? carbon-measurements { measurement-id: measurement-id })
        measurement
        (if (and (is-eq (get parcel-id measurement) (get parcel-id acc))
                 (get is-verified measurement))
            { parcel-id: (get parcel-id acc), count: (+ (get count acc) u1) }
            acc)
        acc))

;; Applies ecosystem-specific multipliers for environmental value
(define-private (ecosystem-multiplier (eco-type (string-ascii 50)) (annual-rate uint))
    (let ((base-multiplier (if (is-eq eco-type "forest") 
                         u150
                         (if (is-eq eco-type "wetland") 
                             u125
                             (if (is-eq eco-type "grassland") 
                                 u110
                                 (if (is-eq eco-type "agricultural") 
                                     u105
                                     u100)))))
          (performance-bonus (if (>= annual-rate (* min-sequestration-rate u2))
                                u20
                                u0)))
        (+ base-multiplier performance-bonus)))

;; Calculates total rewards with performance bonuses and multipliers
(define-public (calculate-rewards (parcel-id uint))
    (let ((parcel (unwrap! (map-get? land-parcels { parcel-id: parcel-id }) ERR-LAND-PARCEL-NOT-FOUND))
          (owner-address (get owner parcel))
          (area (get area-hectares parcel))
          (eco-type (get ecosystem-type parcel)))
        
        (asserts! (parcel-exists-and-active? parcel-id) ERR-LAND-PARCEL-NOT-FOUND)
        (asserts! (get is-active parcel) ERR-LAND-PARCEL-NOT-FOUND)
        
        (let ((baseline (find-baseline parcel-id))
              (latest (find-latest parcel-id)))
            
            (asserts! (> (get earliest-id baseline) u0) ERR-MEASUREMENT-NOT-FOUND)
            (asserts! (> (get latest-id latest) u0) ERR-MEASUREMENT-NOT-FOUND)
            (asserts! (not (is-eq (get earliest-id baseline) 
                                  (get latest-id latest))) ERR-INVALID-TIMEFRAME)
            
            (let ((baseline-carbon (get carbon baseline))
                  (current-carbon (get carbon latest))
                  (baseline-time (get earliest-time baseline))
                  (current-time (get latest-time latest))
                  (annual-rate (annualize-sequestration 
                                               baseline-carbon current-carbon 
                                               baseline-time current-time)))
                
                (asserts! (>= annual-rate min-sequestration-rate) ERR-INVALID-DATA)
                
                (let ((base-reward (* annual-rate area stx-per-carbon-ton))
                      (quality-factor (quality-score parcel-id))
                      (eco-factor (ecosystem-multiplier eco-type annual-rate))
                      (time-factor (min-value u200 (max-value u50 (/ (- current-time baseline-time) u2628))))
                      
                      (total-reward (/ (* base-reward 
                                         quality-factor 
                                         eco-factor 
                                         time-factor) 
                                      u1000000)))
                    
                    (let ((existing-rewards (default-to 
                                            { total-earned: u0, last-claim: u0, pending-amount: u0 }
                                            (map-get? owner-rewards { owner: owner-address }))))
                        
                        (map-set owner-rewards
                            { owner: owner-address }
                            (merge existing-rewards {
                                pending-amount: (+ (get pending-amount existing-rewards) total-reward),
                                last-claim: block-height
                            }))
                        
                        (ok { 
                            reward-amount: total-reward,
                            annual-rate: annual-rate,
                            baseline-carbon: baseline-carbon,
                            current-carbon: current-carbon,
                            quality-factor: quality-factor,
                            eco-factor: eco-factor,
                            time-factor: time-factor
                        })))))))

;; Distributes earned rewards to landowners
(define-public (claim-rewards)
    (let ((reward-info (unwrap! (map-get? owner-rewards { owner: tx-sender }) ERR-INSUFFICIENT-BALANCE))
          (pending (get pending-amount reward-info)))
        
        (asserts! (> pending u0) ERR-INSUFFICIENT-BALANCE)
        (asserts! (>= (var-get reward-pool-balance) pending) ERR-INSUFFICIENT-BALANCE)
        
        (try! (stx-transfer? pending (as-contract tx-sender) tx-sender))
        
        (map-set owner-rewards
            { owner: tx-sender }
            (merge reward-info {
                total-earned: (+ (get total-earned reward-info) pending),
                last-claim: block-height,
                pending-amount: u0
            }))
        
        (var-set reward-pool-balance (- (var-get reward-pool-balance) pending))
        
        (ok pending)))

;; Adds funds to the reward pool for sustainable incentive distribution
(define-public (fund-reward-pool (amount uint))
    (begin
        (asserts! (valid-amount? amount) ERR-INVALID-DATA)
        (asserts! (> amount u0) ERR-INVALID-DATA)
        
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (var-set reward-pool-balance (+ (var-get reward-pool-balance) amount))
        (ok amount)))

;; Deactivates a land parcel from active tracking
(define-public (deactivate-parcel (parcel-id uint))
    (let ((parcel (unwrap! (map-get? land-parcels { parcel-id: parcel-id }) ERR-LAND-PARCEL-NOT-FOUND)))
        (asserts! (parcel-exists-and-active? parcel-id) ERR-LAND-PARCEL-NOT-FOUND)
        (asserts! (is-eq (get owner parcel) tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (get is-active parcel) ERR-LAND-PARCEL-NOT-FOUND)
        
        (map-set land-parcels
            { parcel-id: parcel-id }
            (merge parcel { is-active: false }))
        
        (ok true)))

;; Retrieves complete information about a registered land parcel
(define-read-only (get-parcel-info (parcel-id uint))
    (map-get? land-parcels { parcel-id: parcel-id }))

;; Retrieves detailed information about a carbon measurement
(define-read-only (get-measurement-info (measurement-id uint))
    (map-get? carbon-measurements { measurement-id: measurement-id }))

;; Retrieves verifier credentials and activity statistics
(define-read-only (get-verifier-info (verifier principal))
    (map-get? approved-verifiers { verifier: verifier }))

;; Retrieves landowner reward summary and claim history
(define-read-only (get-reward-info (owner principal))
    (map-get? owner-rewards { owner: owner }))

;; Returns overall system statistics and performance metrics
(define-read-only (get-platform-stats)
    {
        total-parcels: (- (var-get land-parcel-counter) u1),
        total-measurements: (- (var-get measurement-counter) u1),
        total-carbon: (var-get total-carbon-captured),
        pool-balance: (var-get reward-pool-balance)
    })

;; Provides comprehensive analysis of property carbon performance
(define-read-only (get-performance-analysis (parcel-id uint))
    (match (map-get? land-parcels { parcel-id: parcel-id })
        parcel
        (let ((baseline (find-baseline parcel-id))
              (latest (find-latest parcel-id)))
            (if (and (> (get earliest-id baseline) u0)
                     (> (get latest-id latest) u0))
                (ok {
                    parcel-id: parcel-id,
                    baseline-carbon: (get carbon baseline),
                    current-carbon: (get carbon latest),
                    baseline-time: (get earliest-time baseline),
                    current-time: (get latest-time latest),
                    annual-rate: (annualize-sequestration 
                                                (get carbon baseline)
                                                (get carbon latest)
                                                (get earliest-time baseline)
                                                (get latest-time latest)),
                    verified-count: (get count (count-verified parcel-id)),
                    quality-score: (quality-score parcel-id),
                    eco-multiplier: (ecosystem-multiplier (get ecosystem-type parcel) 
                                                               (annualize-sequestration 
                                                                (get carbon baseline)
                                                                (get carbon latest)
                                                                (get earliest-time baseline)
                                                                (get latest-time latest)))
                })
                ERR-MEASUREMENT-NOT-FOUND))
        ERR-LAND-PARCEL-NOT-FOUND))

;; Estimates potential rewards without modifying state
(define-read-only (estimate-rewards (parcel-id uint))
    (match (map-get? land-parcels { parcel-id: parcel-id })
        parcel
        (let ((baseline (find-baseline parcel-id))
              (latest (find-latest parcel-id))
              (area (get area-hectares parcel))
              (eco-type (get ecosystem-type parcel)))
            
            (if (and (> (get earliest-id baseline) u0)
                     (> (get latest-id latest) u0)
                     (not (is-eq (get earliest-id baseline) 
                                 (get latest-id latest))))
                (let ((baseline-carbon (get carbon baseline))
                      (current-carbon (get carbon latest))
                      (baseline-time (get earliest-time baseline))
                      (current-time (get latest-time latest))
                      (annual-rate (annualize-sequestration 
                                                   baseline-carbon current-carbon 
                                                   baseline-time current-time)))
                    
                    (if (>= annual-rate min-sequestration-rate)
                        (let ((base-reward (* annual-rate area stx-per-carbon-ton))
                              (quality-factor (quality-score parcel-id))
                              (eco-factor (ecosystem-multiplier eco-type annual-rate))
                              (time-factor (min-value u200 (max-value u50 (/ (- current-time baseline-time) u2628))))
                              (estimated-reward (/ (* base-reward 
                                                     quality-factor 
                                                     eco-factor 
                                                     time-factor) 
                                                  u1000000)))
                            (ok estimated-reward))
                        (ok u0)))
                ERR-MEASUREMENT-NOT-FOUND))
        ERR-LAND-PARCEL-NOT-FOUND))

;; Emergency withdrawal function for contract administrator
(define-public (emergency-withdraw (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (>= (var-get reward-pool-balance) amount) ERR-INSUFFICIENT-BALANCE)
        (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
        (var-set reward-pool-balance (- (var-get reward-pool-balance) amount))
        (ok amount)))

;; Revokes verification authority from a validator
(define-public (revoke-verifier (verifier-address principal))
    (let ((verifier-info (unwrap! (map-get? approved-verifiers { verifier: verifier-address }) ERR-VERIFIER-NOT-APPROVED)))
        (asserts! (is-eq tx-sender contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (valid-principal? verifier-address) ERR-VERIFIER-NOT-APPROVED)
        (asserts! (get is-active verifier-info) ERR-VERIFIER-NOT-APPROVED)
        
        (map-set approved-verifiers
            { verifier: verifier-address }
            (merge verifier-info { is-active: false }))
        
        (ok true)))