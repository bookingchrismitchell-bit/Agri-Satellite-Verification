;; Field NFT Contract
;; NFT per field with geohash boundary metadata

;; Define the NFT
(define-non-fungible-token field-nft uint)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-GEOHASH (err u103))
(define-constant ERR-TRANSFER-FAILED (err u104))
(define-constant ERR-INVALID-FIELD-DATA (err u105))

;; Data variables
(define-data-var last-field-id uint u0)
(define-data-var contract-owner principal tx-sender)

;; Field metadata structure
(define-map field-metadata
  uint
  {
    owner: principal,
    geohash: (string-ascii 12),
    area-hectares: uint,
    registration-height: uint,
    active: bool,
    metadata-uri: (optional (string-ascii 256))
  }
)

;; Geohash registry to prevent duplicate fields
(define-map geohash-registry
  (string-ascii 12)
  uint
)

;; Field transfer history
(define-map transfer-history
  { field-id: uint, index: uint }
  {
    from: principal,
    to: principal,
    block-height: uint
  }
)

(define-map field-transfer-count
  uint
  uint
)

;; Read-only functions

(define-read-only (get-last-field-id)
  (ok (var-get last-field-id))
)

(define-read-only (get-field-owner (field-id uint))
  (ok (nft-get-owner? field-nft field-id))
)

(define-read-only (get-field-metadata (field-id uint))
  (ok (map-get? field-metadata field-id))
)

(define-read-only (get-field-by-geohash (geohash (string-ascii 12)))
  (ok (map-get? geohash-registry geohash))
)

(define-read-only (get-transfer-history (field-id uint) (index uint))
  (ok (map-get? transfer-history { field-id: field-id, index: index }))
)

(define-read-only (get-transfer-count (field-id uint))
  (ok (default-to u0 (map-get? field-transfer-count field-id)))
)

(define-read-only (is-field-active (field-id uint))
  (match (map-get? field-metadata field-id)
    metadata (ok (get active metadata))
    (ok false)
  )
)

(define-read-only (get-contract-owner)
  (ok (var-get contract-owner))
)

;; Private functions

(define-private (is-valid-geohash (geohash (string-ascii 12)))
  (and
    (> (len geohash) u0)
    (<= (len geohash) u12)
  )
)

(define-private (record-transfer (field-id uint) (from principal) (to principal))
  (begin
    (let
      (
        (current-count (default-to u0 (map-get? field-transfer-count field-id)))
      )
      (map-set transfer-history
        { field-id: field-id, index: current-count }
        {
          from: from,
          to: to,
          block-height: stacks-block-height
        }
      )
      (map-set field-transfer-count field-id (+ current-count u1))
    )
    true
  )
)

;; Public functions

(define-public (mint-field (geohash (string-ascii 12)) (area-hectares uint) (metadata-uri (optional (string-ascii 256))))
  (let
    (
      (new-field-id (+ (var-get last-field-id) u1))
      (sender tx-sender)
    )
    (asserts! (is-valid-geohash geohash) ERR-INVALID-GEOHASH)
    (asserts! (> area-hectares u0) ERR-INVALID-FIELD-DATA)
    (asserts! (is-none (map-get? geohash-registry geohash)) ERR-ALREADY-EXISTS)
    
    (try! (nft-mint? field-nft new-field-id sender))
    
    (map-set field-metadata new-field-id
      {
        owner: sender,
        geohash: geohash,
        area-hectares: area-hectares,
        registration-height: stacks-block-height,
        active: true,
        metadata-uri: metadata-uri
      }
    )
    
    (map-set geohash-registry geohash new-field-id)
    (var-set last-field-id new-field-id)
    
    (ok new-field-id)
  )
)

(define-public (transfer-field (field-id uint) (recipient principal))
  (let
    (
      (sender tx-sender)
      (current-owner (unwrap! (nft-get-owner? field-nft field-id) ERR-NOT-FOUND))
    )
    (asserts! (is-eq sender current-owner) ERR-NOT-AUTHORIZED)
    
    (try! (nft-transfer? field-nft field-id sender recipient))
    (record-transfer field-id sender recipient)
    
    (match (map-get? field-metadata field-id)
      metadata
        (map-set field-metadata field-id
          (merge metadata { owner: recipient })
        )
      false
    )
    
    (ok true)
  )
)

(define-public (update-metadata-uri (field-id uint) (new-uri (string-ascii 256)))
  (let
    (
      (sender tx-sender)
      (current-owner (unwrap! (nft-get-owner? field-nft field-id) ERR-NOT-FOUND))
    )
    (asserts! (is-eq sender current-owner) ERR-NOT-AUTHORIZED)
    
    (match (map-get? field-metadata field-id)
      metadata
        (begin
          (map-set field-metadata field-id
            (merge metadata { metadata-uri: (some new-uri) })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

(define-public (deactivate-field (field-id uint))
  (let
    (
      (sender tx-sender)
      (current-owner (unwrap! (nft-get-owner? field-nft field-id) ERR-NOT-FOUND))
    )
    (asserts! (is-eq sender current-owner) ERR-NOT-AUTHORIZED)
    
    (match (map-get? field-metadata field-id)
      metadata
        (begin
          (map-set field-metadata field-id
            (merge metadata { active: false })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

(define-public (reactivate-field (field-id uint))
  (let
    (
      (sender tx-sender)
      (current-owner (unwrap! (nft-get-owner? field-nft field-id) ERR-NOT-FOUND))
    )
    (asserts! (is-eq sender current-owner) ERR-NOT-AUTHORIZED)
    
    (match (map-get? field-metadata field-id)
      metadata
        (begin
          (map-set field-metadata field-id
            (merge metadata { active: true })
          )
          (ok true)
        )
      ERR-NOT-FOUND
    )
  )
)

(define-public (set-contract-owner (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (var-set contract-owner new-owner)
    (ok true)
  )
)

;; title: field-nft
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

