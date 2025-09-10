;; Sustainability Scorer Smart Contract
;; Calculates and maintains sustainability scores for fashion garments

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u10))
(define-constant ERR-GARMENT-NOT-FOUND (err u11))
(define-constant ERR-INVALID-METRICS (err u12))
(define-constant ERR-SCORE-NOT-FOUND (err u13))
(define-constant ERR-INVALID-PERCENTAGE (err u14))
(define-constant ERR-CALCULATION-ERROR (err u15))

;; Constants for scoring weights (out of 100)
(define-constant RECYCLING-WEIGHT u30)
(define-constant CARBON-WEIGHT u25)
(define-constant WATER-WEIGHT u20)
(define-constant LABOR-WEIGHT u25)
(define-constant MAX-SCORE u100)
(define-constant MIN-SCORE u0)

;; Maximum values for normalization
(define-constant MAX-CARBON-FOOTPRINT u1000) ;; kg CO2 equivalent
(define-constant MAX-WATER-USAGE u500) ;; liters per garment
(define-constant MAX-RECYCLING-PERCENTAGE u100)
(define-constant MAX-LABOR-SCORE u100)

;; Data structures
(define-map sustainability-metrics
  { garment-id: (buff 32) }
  {
    recycling-percentage: uint,
    carbon-footprint: uint,
    water-usage: uint,
    labor-score: uint,
    last-updated: uint,
    updated-by: principal
  }
)

(define-map sustainability-scores
  { garment-id: (buff 32) }
  {
    total-score: uint,
    recycling-score: uint,
    carbon-score: uint,
    water-score: uint,
    labor-score: uint,
    last-calculated: uint,
    calculation-count: uint
  }
)

;; Score calculation counter
(define-data-var total-calculations uint u0)

;; Authorized assessors (can be extended for multi-party validation)
(define-map authorized-assessors principal bool)

;; Public functions

;; Initialize contract with default authorized assessors
(define-public (initialize)
  (begin
    (map-set authorized-assessors tx-sender true)
    (ok true)
  )
)

;; Add authorized assessor
(define-public (add-assessor (assessor principal))
  (begin
    ;; Only existing assessors can add new ones
    (asserts! (default-to false (map-get? authorized-assessors tx-sender)) ERR-NOT-AUTHORIZED)
    (map-set authorized-assessors assessor true)
    (ok true)
  )
)

;; Submit sustainability metrics for a garment
(define-public (submit-metrics
    (garment-id (buff 32))
    (recycling-percentage uint)
    (carbon-footprint uint)
    (water-usage uint)
    (labor-score uint)
  )
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    ;; Validate assessor authorization
    (asserts! (default-to false (map-get? authorized-assessors tx-sender)) ERR-NOT-AUTHORIZED)
    
    ;; Validate input ranges
    (asserts! (<= recycling-percentage MAX-RECYCLING-PERCENTAGE) ERR-INVALID-PERCENTAGE)
    (asserts! (<= carbon-footprint MAX-CARBON-FOOTPRINT) ERR-INVALID-METRICS)
    (asserts! (<= water-usage MAX-WATER-USAGE) ERR-INVALID-METRICS)
    (asserts! (<= labor-score MAX-LABOR-SCORE) ERR-INVALID-METRICS)
    
    ;; Store metrics
    (map-set sustainability-metrics
      { garment-id: garment-id }
      {
        recycling-percentage: recycling-percentage,
        carbon-footprint: carbon-footprint,
        water-usage: water-usage,
        labor-score: labor-score,
        last-updated: current-time,
        updated-by: tx-sender
      }
    )
    
    ;; Automatically calculate score after submitting metrics
    (calculate-score garment-id)
  )
)

;; Calculate sustainability score for a garment
(define-public (calculate-score (garment-id (buff 32)))
  (let (
    (metrics (unwrap! (map-get? sustainability-metrics { garment-id: garment-id }) ERR-GARMENT-NOT-FOUND))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (existing-score (map-get? sustainability-scores { garment-id: garment-id }))
    (calculation-count (match existing-score
      score (+ (get calculation-count score) u1)
      u1
    ))
  )
    (let (
      ;; Calculate individual component scores
      (recycling-score (calculate-recycling-score (get recycling-percentage metrics)))
      (carbon-score (calculate-carbon-score (get carbon-footprint metrics)))
      (water-score (calculate-water-score (get water-usage metrics)))
      (labor-component-score (get labor-score metrics))
      
      ;; Calculate weighted total score
      (total-score (calculate-weighted-total recycling-score carbon-score water-score labor-component-score))
    )
      ;; Store calculated scores
      (map-set sustainability-scores
        { garment-id: garment-id }
        {
          total-score: total-score,
          recycling-score: recycling-score,
          carbon-score: carbon-score,
          water-score: water-score,
          labor-score: labor-component-score,
          last-calculated: current-time,
          calculation-count: calculation-count
        }
      )
      
      ;; Update global counter
      (var-set total-calculations (+ (var-get total-calculations) u1))
      
      (ok total-score)
    )
  )
)

;; Update existing metrics (only specific fields)
(define-public (update-recycling-metrics
    (garment-id (buff 32))
    (new-recycling-percentage uint)
  )
  (let (
    (existing-metrics (unwrap! (map-get? sustainability-metrics { garment-id: garment-id }) ERR-GARMENT-NOT-FOUND))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    ;; Validate authorization
    (asserts! (default-to false (map-get? authorized-assessors tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-recycling-percentage MAX-RECYCLING-PERCENTAGE) ERR-INVALID-PERCENTAGE)
    
    ;; Update only recycling percentage
    (map-set sustainability-metrics
      { garment-id: garment-id }
      (merge existing-metrics
        {
          recycling-percentage: new-recycling-percentage,
          last-updated: current-time,
          updated-by: tx-sender
        }
      )
    )
    
    ;; Recalculate score
    (calculate-score garment-id)
  )
)

;; Read-only functions

;; Get sustainability score for a garment
(define-read-only (get-score (garment-id (buff 32)))
  (map-get? sustainability-scores { garment-id: garment-id })
)

;; Get sustainability metrics for a garment
(define-read-only (get-metrics (garment-id (buff 32)))
  (map-get? sustainability-metrics { garment-id: garment-id })
)

;; Get total score only
(define-read-only (get-total-score (garment-id (buff 32)))
  (match (map-get? sustainability-scores { garment-id: garment-id })
    score-data (some (get total-score score-data))
    none
  )
)

;; Check if garment has sustainability data
(define-read-only (has-sustainability-data (garment-id (buff 32)))
  (is-some (map-get? sustainability-metrics { garment-id: garment-id }))
)

;; Get sustainability grade (A, B, C, D, F)
(define-read-only (get-sustainability-grade (garment-id (buff 32)))
  (match (get-total-score garment-id)
    total-score (get-grade-from-score total-score)
    "N/A"
  )
)

;; Check if principal is authorized assessor
(define-read-only (is-authorized-assessor (assessor principal))
  (default-to false (map-get? authorized-assessors assessor))
)

;; Get total number of calculations performed
(define-read-only (get-total-calculations)
  (var-get total-calculations)
)

;; Private helper functions

;; Calculate recycling component score (higher recycling = higher score)
(define-private (calculate-recycling-score (recycling-percentage uint))
  ;; Direct percentage mapping (0-100 maps to 0-100)
  recycling-percentage
)

;; Calculate carbon footprint score (lower carbon = higher score)
(define-private (calculate-carbon-score (carbon-footprint uint))
  (if (is-eq carbon-footprint u0)
    MAX-SCORE
    (if (>= carbon-footprint MAX-CARBON-FOOTPRINT)
      MIN-SCORE
      ;; Inverse relationship: high carbon = low score
      (- MAX-SCORE (/ (* carbon-footprint MAX-SCORE) MAX-CARBON-FOOTPRINT))
    )
  )
)

;; Calculate water usage score (lower water usage = higher score)
(define-private (calculate-water-score (water-usage uint))
  (if (is-eq water-usage u0)
    MAX-SCORE
    (if (>= water-usage MAX-WATER-USAGE)
      MIN-SCORE
      ;; Inverse relationship: high water usage = low score
      (- MAX-SCORE (/ (* water-usage MAX-SCORE) MAX-WATER-USAGE))
    )
  )
)

;; Calculate weighted total score
(define-private (calculate-weighted-total
    (recycling-score uint)
    (carbon-score uint)
    (water-score uint)
    (labor-score uint)
  )
  (let (
    (weighted-recycling (* recycling-score RECYCLING-WEIGHT))
    (weighted-carbon (* carbon-score CARBON-WEIGHT))
    (weighted-water (* water-score WATER-WEIGHT))
    (weighted-labor (* labor-score LABOR-WEIGHT))
    (total-weighted (+ weighted-recycling weighted-carbon weighted-water weighted-labor))
  )
    ;; Divide by 100 to get final score (since weights sum to 100)
    (/ total-weighted u100)
  )
)

;; Convert numeric score to letter grade
(define-private (get-grade-from-score (score uint))
  (if (>= score u90)
    "A"
    (if (>= score u80)
      "B"
      (if (>= score u70)
        "C"
        (if (>= score u60)
          "D"
          "F"
        )
      )
    )
  )
)


;; title: sustainability-scorer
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

