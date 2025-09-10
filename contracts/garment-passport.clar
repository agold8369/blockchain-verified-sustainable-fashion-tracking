;; Garment Passport Smart Contract
;; Manages unique digital identities for fashion garments with lifecycle tracking

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u1))
(define-constant ERR-GARMENT-NOT-FOUND (err u2))
(define-constant ERR-GARMENT-ALREADY-EXISTS (err u3))
(define-constant ERR-INVALID-OWNER (err u4))
(define-constant ERR-INVALID-DATA (err u5))
(define-constant ERR-LIFECYCLE-LIMIT-EXCEEDED (err u6))

;; Constants
(define-constant MAX-LIFECYCLE-EVENTS u50)
(define-constant CONTRACT-OWNER tx-sender)

;; Data structures
(define-map garments
  { garment-id: (buff 32) }
  {
    owner: principal,
    brand: (string-ascii 100),
    manufacture-date: uint,
    material: (string-ascii 200),
    authenticity-hash: (buff 32),
    created-at: uint,
    event-count: uint
  }
)

(define-map lifecycle-events
  { garment-id: (buff 32), event-index: uint }
  {
    event-type: (string-ascii 50),
    description: (string-ascii 300),
    location: (string-ascii 100),
    timestamp: uint,
    actor: principal,
    metadata: (string-ascii 500)
  }
)

;; Garment registration counter
(define-data-var next-garment-counter uint u0)

;; Public functions

;; Register a new garment with initial data
(define-public (register-garment
    (garment-id (buff 32))
    (brand (string-ascii 100))
    (manufacture-date uint)
    (material (string-ascii 200))
    (authenticity-hash (buff 32))
  )
  (let (
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
  )
    ;; Validate input data
    (asserts! (> (len brand) u0) ERR-INVALID-DATA)
    (asserts! (> (len material) u0) ERR-INVALID-DATA)
    (asserts! (> manufacture-date u0) ERR-INVALID-DATA)
    
    ;; Ensure garment doesn't already exist
    (asserts! (is-none (map-get? garments { garment-id: garment-id })) ERR-GARMENT-ALREADY-EXISTS)
    
    ;; Create garment record
    (map-set garments
      { garment-id: garment-id }
      {
        owner: tx-sender,
        brand: brand,
        manufacture-date: manufacture-date,
        material: material,
        authenticity-hash: authenticity-hash,
        created-at: current-time,
        event-count: u0
      }
    )
    
    ;; Add initial creation event
    (map-set lifecycle-events
      { garment-id: garment-id, event-index: u0 }
      {
        event-type: "CREATION",
        description: "Garment registered in blockchain passport system",
        location: "Manufacturing Facility",
        timestamp: current-time,
        actor: tx-sender,
        metadata: (concat "Brand: " brand)
      }
    )
    
    ;; Update garment event count
    (map-set garments
      { garment-id: garment-id }
      (merge
        (unwrap-panic (map-get? garments { garment-id: garment-id }))
        { event-count: u1 }
      )
    )
    
    ;; Increment global counter
    (var-set next-garment-counter (+ (var-get next-garment-counter) u1))
    
    (ok true)
  )
)

;; Transfer ownership of a garment
(define-public (transfer-ownership
    (garment-id (buff 32))
    (new-owner principal)
  )
  (let (
    (garment (unwrap! (map-get? garments { garment-id: garment-id }) ERR-GARMENT-NOT-FOUND))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (current-event-count (get event-count garment))
  )
    ;; Verify sender is current owner
    (asserts! (is-eq tx-sender (get owner garment)) ERR-NOT-AUTHORIZED)
    
    ;; Validate new owner
    (asserts! (not (is-eq tx-sender new-owner)) ERR-INVALID-OWNER)
    
    ;; Check event limit
    (asserts! (< current-event-count MAX-LIFECYCLE-EVENTS) ERR-LIFECYCLE-LIMIT-EXCEEDED)
    
    ;; Update ownership
    (map-set garments
      { garment-id: garment-id }
      (merge garment { owner: new-owner, event-count: (+ current-event-count u1) })
    )
    
    ;; Add ownership transfer event
    (map-set lifecycle-events
      { garment-id: garment-id, event-index: current-event-count }
      {
        event-type: "OWNERSHIP_TRANSFER",
        description: "Garment ownership transferred",
        location: "Supply Chain",
        timestamp: current-time,
        actor: tx-sender,
        metadata: (concat "New Owner: " (principal-to-string new-owner))
      }
    )
    
    (ok true)
  )
)

;; Add a lifecycle event to a garment
(define-public (add-lifecycle-event
    (garment-id (buff 32))
    (event-type (string-ascii 50))
    (description (string-ascii 300))
    (location (string-ascii 100))
    (metadata (string-ascii 500))
  )
  (let (
    (garment (unwrap! (map-get? garments { garment-id: garment-id }) ERR-GARMENT-NOT-FOUND))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (current-event-count (get event-count garment))
  )
    ;; Verify sender is owner or authorized actor
    (asserts! (is-eq tx-sender (get owner garment)) ERR-NOT-AUTHORIZED)
    
    ;; Validate input data
    (asserts! (> (len event-type) u0) ERR-INVALID-DATA)
    (asserts! (> (len description) u0) ERR-INVALID-DATA)
    
    ;; Check event limit
    (asserts! (< current-event-count MAX-LIFECYCLE-EVENTS) ERR-LIFECYCLE-LIMIT-EXCEEDED)
    
    ;; Add lifecycle event
    (map-set lifecycle-events
      { garment-id: garment-id, event-index: current-event-count }
      {
        event-type: event-type,
        description: description,
        location: location,
        timestamp: current-time,
        actor: tx-sender,
        metadata: metadata
      }
    )
    
    ;; Update event count
    (map-set garments
      { garment-id: garment-id }
      (merge garment { event-count: (+ current-event-count u1) })
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get garment information
(define-read-only (get-garment (garment-id (buff 32)))
  (map-get? garments { garment-id: garment-id })
)

;; Get specific lifecycle event
(define-read-only (get-lifecycle-event (garment-id (buff 32)) (event-index uint))
  (map-get? lifecycle-events { garment-id: garment-id, event-index: event-index })
)

;; Verify garment authenticity
(define-read-only (is-authentic (garment-id (buff 32)) (expected-hash (buff 32)))
  (match (map-get? garments { garment-id: garment-id })
    garment (is-eq (get authenticity-hash garment) expected-hash)
    false
  )
)

;; Get garment owner
(define-read-only (get-garment-owner (garment-id (buff 32)))
  (match (map-get? garments { garment-id: garment-id })
    garment (some (get owner garment))
    none
  )
)

;; Get total event count for a garment
(define-read-only (get-event-count (garment-id (buff 32)))
  (match (map-get? garments { garment-id: garment-id })
    garment (get event-count garment)
    u0
  )
)

;; Check if garment exists
(define-read-only (garment-exists (garment-id (buff 32)))
  (is-some (map-get? garments { garment-id: garment-id }))
)

;; Get total registered garments count
(define-read-only (get-total-garments)
  (var-get next-garment-counter)
)

;; Utility function to convert principal to string (simplified)
(define-read-only (principal-to-string (address principal))
  "Principal Address" ;; Simplified - in production would implement full conversion
)


;; title: garment-passport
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

