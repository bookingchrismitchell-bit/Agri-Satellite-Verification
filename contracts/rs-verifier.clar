;; Remote Sensing Verifier Contract
;; Attestor registry and proofs for crop classification

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-ALREADY-EXISTS (err u202))
(define-constant ERR-INSUFFICIENT-STAKE (err u203))
(define-constant ERR-INVALID-ATTESTATION (err u204))
(define-constant ERR-ATTESTOR-NOT-ACTIVE (err u205))
(define-constant ERR-FIELD-NOT-FOUND (err u206))
(define-constant ERR-ALREADY-ATTESTED (err u207))

;; Constants
(define-constant MIN-STAKE-AMOUNT u1000000) ;; Minimum stake in microSTX
(define-constant CONTRACT-OWNER tx-sender)

;; Data variables
(define-data-var total-attestors uint u0)
(define-data-var total-attestations uint u0)
(define-data-var min-stake uint MIN-STAKE-AMOUNT)

;; Attestor registry
(define-map attestors
  principal
  {
    stake-amount: uint,
    registration-height: uint,
    active: bool,
    total-attestations: uint,
    reputation-score: uint
  }
)

;; Attestation records
(define-map attestations
  { field-id: uint, attestation-id: uint }
  {
    attestor: principal,
    crop-type: (string-ascii 32),
    confidence-score: uint,
    timestamp: uint,
    data-hash: (buff 32),
    verified: bool
  }
)

;; Field attestation counter
(define-map field-attestation-count
  uint
  uint
)

;; Track attestor's attestations per field (prevent duplicates)
(define-map attestor-field-record
  { attestor: principal, field-id: uint }
  bool
)

;; Attestor list for iteration
(define-map attestor-index
  uint
  principal
)

;; Read-only functions

(define-read-only (get-attestor-info (attestor principal))
  (ok (map-get? attestors attestor))
)

(define-read-only (get-attestation (field-id uint) (attestation-id uint))
  (ok (map-get? attestations { field-id: field-id, attestation-id: attestation-id }))
)

(define-read-only (get-field-attestation-count (field-id uint))
  (ok (default-to u0 (map-get? field-attestation-count field-id)))
)

(define-read-only (has-attested (attestor principal) (field-id uint))
  (ok (default-to false (map-get? attestor-field-record { attestor: attestor, field-id: field-id })))
)

(define-read-only (get-total-attestors)
  (ok (var-get total-attestors))
)

(define-read-only (get-total-attestations)
  (ok (var-get total-attestations))
)

(define-read-only (get-min-stake)
  (ok (var-get min-stake))
)

(define-read-only (is-attestor-active (attestor principal))
  (match (map-get? attestors attestor)
    info (ok (get active info))
    (ok false)
  )
)

(define-read-only (get-attestor-by-index (index uint))
  (ok (map-get? attestor-index index))
)

;; Private functions

(define-private (is-valid-crop-type (crop-type (string-ascii 32)))
  (and
    (> (len crop-type) u0)
    (<= (len crop-type) u32)
  )
)

(define-private (is-valid-confidence (confidence uint))
  (and
    (>= confidence u0)
    (<= confidence u100)
  )
)

(define-private (update-attestor-stats (attestor principal))
  (match (map-get? attestors attestor)
    info
      (begin
        (map-set attestors attestor
          (merge info {
            total-attestations: (+ (get total-attestations info) u1),
            reputation-score: (+ (get reputation-score info) u1)
          })
        )
        true
      )
    false
  )
)

;; Public functions

(define-public (register-attestor)
  (let
    (
      (sender tx-sender)
      (current-index (var-get total-attestors))
    )
    (asserts! (is-none (map-get? attestors sender)) ERR-ALREADY-EXISTS)
    (asserts! (>= (stx-get-balance sender) (var-get min-stake)) ERR-INSUFFICIENT-STAKE)
    
    (try! (stx-transfer? (var-get min-stake) sender (as-contract tx-sender)))
    
    (map-set attestors sender
      {
        stake-amount: (var-get min-stake),
        registration-height: stacks-block-height,
        active: true,
        total-attestations: u0,
        reputation-score: u100
      }
    )
    
    (map-set attestor-index current-index sender)
    (var-set total-attestors (+ current-index u1))
    
    (ok true)
  )
)

(define-public (submit-attestation
  (field-id uint)
  (crop-type (string-ascii 32))
  (confidence-score uint)
  (data-hash (buff 32))
)
  (let
    (
      (sender tx-sender)
      (attestor-info (unwrap! (map-get? attestors sender) ERR-NOT-AUTHORIZED))
      (current-count (default-to u0 (map-get? field-attestation-count field-id)))
    )
    (asserts! (get active attestor-info) ERR-ATTESTOR-NOT-ACTIVE)
    (asserts! (is-valid-crop-type crop-type) ERR-INVALID-ATTESTATION)
    (asserts! (is-valid-confidence confidence-score) ERR-INVALID-ATTESTATION)
    (asserts! (not (default-to false (map-get? attestor-field-record { attestor: sender, field-id: field-id }))) ERR-ALREADY-ATTESTED)
    
    (map-set attestations
      { field-id: field-id, attestation-id: current-count }
      {
        attestor: sender,
        crop-type: crop-type,
        confidence-score: confidence-score,
        timestamp: stacks-block-height,
        data-hash: data-hash,
        verified: true
      }
    )
    
    (map-set field-attestation-count field-id (+ current-count u1))
    (map-set attestor-field-record { attestor: sender, field-id: field-id } true)
    
    (update-attestor-stats sender)
    (var-set total-attestations (+ (var-get total-attestations) u1))
    
    (ok current-count)
  )
)

(define-public (deactivate-attestor (attestor principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (match (map-get? attestors attestor)
      info
        (begin
          (map-set attestors attestor
            (merge info { active: false })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

(define-public (reactivate-attestor (attestor principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (match (map-get? attestors attestor)
      info
        (begin
          (map-set attestors attestor
            (merge info { active: true })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

(define-public (increase-stake (amount uint))
  (let
    (
      (sender tx-sender)
      (attestor-info (unwrap! (map-get? attestors sender) ERR-NOT-AUTHORIZED))
    )
    (asserts! (> amount u0) ERR-INSUFFICIENT-STAKE)
    
    (try! (stx-transfer? amount sender (as-contract tx-sender)))
    
    (map-set attestors sender
      (merge attestor-info {
        stake-amount: (+ (get stake-amount attestor-info) amount)
      })
    )
    
    (ok true)
  )
)

(define-public (withdraw-stake)
  (let
    (
      (sender tx-sender)
      (attestor-info (unwrap! (map-get? attestors sender) ERR-NOT-AUTHORIZED))
      (stake (get stake-amount attestor-info))
    )
    (asserts! (not (get active attestor-info)) ERR-ATTESTOR-NOT-ACTIVE)
    
    (try! (as-contract (stx-transfer? stake tx-sender sender)))
    
    (map-delete attestors sender)
    
    (ok stake)
  )
)

(define-public (update-min-stake (new-min-stake uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> new-min-stake u0) ERR-INSUFFICIENT-STAKE)
    (var-set min-stake new-min-stake)
    (ok true)
  )
)

(define-public (verify-attestation (field-id uint) (attestation-id uint) (verified bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (match (map-get? attestations { field-id: field-id, attestation-id: attestation-id })
      attestation
        (begin
          (map-set attestations
            { field-id: field-id, attestation-id: attestation-id }
            (merge attestation { verified: verified })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

;; title: rs-verifier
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

