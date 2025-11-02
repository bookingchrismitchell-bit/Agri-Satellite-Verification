;; Dispute Resolution Contract
;; Stake-based disputes with slashing for false attestations

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-NOT-FOUND (err u301))
(define-constant ERR-ALREADY-EXISTS (err u302))
(define-constant ERR-INSUFFICIENT-STAKE (err u303))
(define-constant ERR-INVALID-DISPUTE (err u304))
(define-constant ERR-DISPUTE-EXPIRED (err u305))
(define-constant ERR-DISPUTE-CLOSED (err u306))
(define-constant ERR-INVALID-VOTE (err u307))
(define-constant ERR-ALREADY-VOTED (err u308))

;; Constants
(define-constant MIN-DISPUTE-STAKE u500000) ;; Minimum stake to open dispute
(define-constant DISPUTE-DURATION u144) ;; ~24 hours in blocks
(define-constant SLASH-PERCENTAGE u50) ;; 50% slashing
(define-constant CONTRACT-OWNER tx-sender)

;; Data variables
(define-data-var total-disputes uint u0)
(define-data-var min-dispute-stake uint MIN-DISPUTE-STAKE)
(define-data-var dispute-duration uint DISPUTE-DURATION)

;; Dispute status
(define-constant STATUS-OPEN u1)
(define-constant STATUS-RESOLVED u2)
(define-constant STATUS-REJECTED u3)

;; Dispute records
(define-map disputes
  uint
  {
    field-id: uint,
    attestation-id: uint,
    challenger: principal,
    challenged-attestor: principal,
    stake-amount: uint,
    reason: (string-ascii 256),
    status: uint,
    opened-at: uint,
    resolved-at: (optional uint),
    votes-for: uint,
    votes-against: uint,
    slashed: bool
  }
)

;; Vote records
(define-map dispute-votes
  { dispute-id: uint, voter: principal }
  {
    vote: bool,
    stake: uint,
    timestamp: uint
  }
)

;; Challenger registry (track active challengers)
(define-map challengers
  principal
  {
    total-disputes: uint,
    successful-disputes: uint,
    stake-locked: uint
  }
)

;; Slashing records
(define-map slashing-records
  { attestor: principal, dispute-id: uint }
  {
    amount-slashed: uint,
    timestamp: uint
  }
)

;; Read-only functions

(define-read-only (get-dispute (dispute-id uint))
  (ok (map-get? disputes dispute-id))
)

(define-read-only (get-vote (dispute-id uint) (voter principal))
  (ok (map-get? dispute-votes { dispute-id: dispute-id, voter: voter }))
)

(define-read-only (get-challenger-info (challenger principal))
  (ok (map-get? challengers challenger))
)

(define-read-only (get-slashing-record (attestor principal) (dispute-id uint))
  (ok (map-get? slashing-records { attestor: attestor, dispute-id: dispute-id }))
)

(define-read-only (get-total-disputes)
  (ok (var-get total-disputes))
)

(define-read-only (is-dispute-active (dispute-id uint))
  (match (map-get? disputes dispute-id)
    dispute
      (ok (and
        (is-eq (get status dispute) STATUS-OPEN)
        (< stacks-block-height (+ (get opened-at dispute) (var-get dispute-duration)))
      ))
    (ok false)
  )
)

(define-read-only (get-dispute-result (dispute-id uint))
  (match (map-get? disputes dispute-id)
    dispute
      (ok {
        status: (get status dispute),
        votes-for: (get votes-for dispute),
        votes-against: (get votes-against dispute),
        slashed: (get slashed dispute)
      })
    ERR-NOT-FOUND
  )
)

;; Private functions

(define-private (is-valid-reason (reason (string-ascii 256)))
  (and
    (> (len reason) u0)
    (<= (len reason) u256)
  )
)

(define-private (calculate-slash-amount (stake-amount uint))
  (/ (* stake-amount SLASH-PERCENTAGE) u100)
)

(define-private (update-challenger-stats (challenger principal) (successful bool))
  (let
    (
      (stats (default-to
        { total-disputes: u0, successful-disputes: u0, stake-locked: u0 }
        (map-get? challengers challenger)
      ))
    )
    (map-set challengers challenger
      {
        total-disputes: (+ (get total-disputes stats) u1),
        successful-disputes: (if successful
          (+ (get successful-disputes stats) u1)
          (get successful-disputes stats)
        ),
        stake-locked: (get stake-locked stats)
      }
    )
    true
  )
)

;; Public functions

(define-public (open-dispute
  (field-id uint)
  (attestation-id uint)
  (challenged-attestor principal)
  (reason (string-ascii 256))
)
  (let
    (
      (sender tx-sender)
      (dispute-id (+ (var-get total-disputes) u1))
      (stake (var-get min-dispute-stake))
    )
    (asserts! (is-valid-reason reason) ERR-INVALID-DISPUTE)
    (asserts! (>= (stx-get-balance sender) stake) ERR-INSUFFICIENT-STAKE)
    
    (try! (stx-transfer? stake sender (as-contract tx-sender)))
    
    (map-set disputes dispute-id
      {
        field-id: field-id,
        attestation-id: attestation-id,
        challenger: sender,
        challenged-attestor: challenged-attestor,
        stake-amount: stake,
        reason: reason,
        status: STATUS-OPEN,
        opened-at: stacks-block-height,
        resolved-at: none,
        votes-for: u0,
        votes-against: u0,
        slashed: false
      }
    )
    
    (var-set total-disputes dispute-id)
    
    (ok dispute-id)
  )
)

(define-public (vote-on-dispute (dispute-id uint) (support bool) (vote-stake uint))
  (let
    (
      (sender tx-sender)
      (dispute (unwrap! (map-get? disputes dispute-id) ERR-NOT-FOUND))
    )
    (asserts! (is-eq (get status dispute) STATUS-OPEN) ERR-DISPUTE-CLOSED)
    (asserts! (< stacks-block-height (+ (get opened-at dispute) (var-get dispute-duration))) ERR-DISPUTE-EXPIRED)
    (asserts! (is-none (map-get? dispute-votes { dispute-id: dispute-id, voter: sender })) ERR-ALREADY-VOTED)
    (asserts! (> vote-stake u0) ERR-INSUFFICIENT-STAKE)
    (asserts! (>= (stx-get-balance sender) vote-stake) ERR-INSUFFICIENT-STAKE)
    
    (try! (stx-transfer? vote-stake sender (as-contract tx-sender)))
    
    (map-set dispute-votes
      { dispute-id: dispute-id, voter: sender }
      {
        vote: support,
        stake: vote-stake,
        timestamp: stacks-block-height
      }
    )
    
    (map-set disputes dispute-id
      (merge dispute {
        votes-for: (if support (+ (get votes-for dispute) vote-stake) (get votes-for dispute)),
        votes-against: (if (not support) (+ (get votes-against dispute) vote-stake) (get votes-against dispute))
      })
    )
    
    (ok true)
  )
)

(define-public (resolve-dispute (dispute-id uint))
  (let
    (
      (dispute (unwrap! (map-get? disputes dispute-id) ERR-NOT-FOUND))
      (votes-for (get votes-for dispute))
      (votes-against (get votes-against dispute))
      (dispute-successful (> votes-for votes-against))
    )
    (asserts! (is-eq (get status dispute) STATUS-OPEN) ERR-DISPUTE-CLOSED)
    (asserts! (>= stacks-block-height (+ (get opened-at dispute) (var-get dispute-duration))) ERR-INVALID-DISPUTE)
    
    (if dispute-successful
      (begin
        ;; Slash the challenged attestor
        (let
          (
            (slash-amount (calculate-slash-amount (get stake-amount dispute)))
          )
          (map-set slashing-records
            { attestor: (get challenged-attestor dispute), dispute-id: dispute-id }
            {
              amount-slashed: slash-amount,
              timestamp: stacks-block-height
            }
          )
          ;; Reward challenger
          (try! (as-contract (stx-transfer? (get stake-amount dispute) tx-sender (get challenger dispute))))
          
          (map-set disputes dispute-id
            (merge dispute {
              status: STATUS-RESOLVED,
              resolved-at: (some stacks-block-height),
              slashed: true
            })
          )
        )
        (update-challenger-stats (get challenger dispute) true)
      )
      (begin
        ;; Reject dispute, return stakes
        (map-set disputes dispute-id
          (merge dispute {
            status: STATUS-REJECTED,
            resolved-at: (some stacks-block-height),
            slashed: false
          })
        )
        (update-challenger-stats (get challenger dispute) false)
      )
    )
    
    (ok dispute-successful)
  )
)

(define-public (withdraw-vote-stake (dispute-id uint))
  (let
    (
      (sender tx-sender)
      (vote (unwrap! (map-get? dispute-votes { dispute-id: dispute-id, voter: sender }) ERR-NOT-FOUND))
      (dispute (unwrap! (map-get? disputes dispute-id) ERR-NOT-FOUND))
    )
    (asserts! (not (is-eq (get status dispute) STATUS-OPEN)) ERR-DISPUTE-CLOSED)
    
    (try! (as-contract (stx-transfer? (get stake vote) tx-sender sender)))
    
    (map-delete dispute-votes { dispute-id: dispute-id, voter: sender })
    
    (ok (get stake vote))
  )
)

(define-public (update-dispute-parameters (new-min-stake uint) (new-duration uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> new-min-stake u0) ERR-INSUFFICIENT-STAKE)
    (asserts! (> new-duration u0) ERR-INVALID-DISPUTE)
    
    (var-set min-dispute-stake new-min-stake)
    (var-set dispute-duration new-duration)
    
    (ok true)
  )
)

;; title: dispute-resolution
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

