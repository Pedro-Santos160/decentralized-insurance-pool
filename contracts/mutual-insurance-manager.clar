;; title: mutual-insurance-manager
;; version: 1.0.0
;; summary: Community insurance pool with automated claims and parametric triggers
;; description: Manages insurance pools, premium calculations, claim processing,
;;              oracle-based triggers, and transparent payout distribution

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-POOL-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-MEMBER (err u102))
(define-constant ERR-NOT-MEMBER (err u103))
(define-constant ERR-INSUFFICIENT-BALANCE (err u104))
(define-constant ERR-CLAIM-NOT-FOUND (err u105))
(define-constant ERR-CLAIM-ALREADY-PROCESSED (err u106))
(define-constant ERR-INVALID-AMOUNT (err u107))
(define-constant ERR-POOL-INACTIVE (err u108))
(define-constant ERR-COVERAGE-EXPIRED (err u109))
(define-constant ERR-INVALID-STATUS (err u110))

;; Pool status
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-SUSPENDED u2)
(define-constant STATUS-CLOSED u3)

;; Claim status
(define-constant CLAIM-PENDING u0)
(define-constant CLAIM-APPROVED u1)
(define-constant CLAIM-REJECTED u2)
(define-constant CLAIM-PAID u3)

;; Risk levels
(define-constant RISK-LOW u1)
(define-constant RISK-MEDIUM u2)
(define-constant RISK-HIGH u3)

;; data vars
(define-data-var pool-counter uint u0)
(define-data-var claim-counter uint u0)
(define-data-var total-premiums-collected uint u0)
(define-data-var total-claims-paid uint u0)

;; data maps
(define-map insurance-pools
  { pool-id: uint }
  {
    name: (string-utf8 100),
    description: (string-utf8 300),
    admin: principal,
    total-pool: uint,
    member-count: uint,
    premium-rate: uint,
    coverage-amount: uint,
    status: uint,
    created-at: uint,
    min-members: uint
  }
)

(define-map pool-members
  { pool-id: uint, member: principal }
  {
    risk-level: uint,
    premium-paid: uint,
    coverage-start: uint,
    coverage-end: uint,
    active: bool,
    claims-filed: uint
  }
)

(define-map claims
  { claim-id: uint }
  {
    pool-id: uint,
    claimant: principal,
    amount: uint,
    description: (string-utf8 500),
    evidence-hash: (buff 32),
    filed-at: uint,
    status: uint,
    processed-at: uint,
    payout-amount: uint,
    trigger-verified: bool
  }
)

(define-map claim-votes
  { claim-id: uint, voter: principal }
  { approved: bool }
)

(define-map claim-vote-count
  { claim-id: uint }
  { approve-count: uint, reject-count: uint }
)

(define-map pool-oracles
  { oracle: principal }
  { authorized: bool, verifications: uint }
)

(define-map member-history
  { member: principal, pool-id: uint }
  { total-premiums: uint, total-payouts: uint }
)

;; private functions
(define-private (is-pool-admin (pool-id uint) (caller principal))
  (let ((pool (unwrap! (map-get? insurance-pools { pool-id: pool-id }) false)))
    (or
      (is-eq caller (get admin pool))
      (is-eq caller CONTRACT-OWNER)
    )
  )
)

(define-private (is-oracle (caller principal))
  (default-to false (get authorized (map-get? pool-oracles { oracle: caller })))
)

(define-private (calculate-premium (risk-level uint) (base-rate uint))
  (* base-rate risk-level)
)

;; public functions
(define-public (create-pool
  (name (string-utf8 100))
  (description (string-utf8 300))
  (premium-rate uint)
  (coverage-amount uint)
  (min-members uint)
)
  (let (
    (pool-id (+ (var-get pool-counter) u1))
  )
    (asserts! (> premium-rate u0) ERR-INVALID-AMOUNT)
    (asserts! (> coverage-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (> min-members u0) ERR-INVALID-AMOUNT)
    
    (map-set insurance-pools
      { pool-id: pool-id }
      {
        name: name,
        description: description,
        admin: tx-sender,
        total-pool: u0,
        member-count: u0,
        premium-rate: premium-rate,
        coverage-amount: coverage-amount,
        status: STATUS-ACTIVE,
        created-at: stacks-block-height,
        min-members: min-members
      }
    )
    
    (var-set pool-counter pool-id)
    (ok pool-id)
  )
)

(define-public (join-pool (pool-id uint) (risk-level uint) (coverage-duration uint))
  (let (
    (pool (unwrap! (map-get? insurance-pools { pool-id: pool-id }) ERR-POOL-NOT-FOUND))
    (existing (map-get? pool-members { pool-id: pool-id, member: tx-sender }))
    (premium (calculate-premium risk-level (get premium-rate pool)))
  )
    (asserts! (is-none existing) ERR-ALREADY-MEMBER)
    (asserts! (is-eq (get status pool) STATUS-ACTIVE) ERR-POOL-INACTIVE)
    (asserts! (<= risk-level RISK-HIGH) ERR-INVALID-STATUS)
    (asserts! (> coverage-duration u0) ERR-INVALID-AMOUNT)
    
    ;; In production, transfer STX premium here
    
    (map-set pool-members
      { pool-id: pool-id, member: tx-sender }
      {
        risk-level: risk-level,
        premium-paid: premium,
        coverage-start: stacks-block-height,
        coverage-end: (+ stacks-block-height coverage-duration),
        active: true,
        claims-filed: u0
      }
    )
    
    (map-set insurance-pools
      { pool-id: pool-id }
      (merge pool {
        total-pool: (+ (get total-pool pool) premium),
        member-count: (+ (get member-count pool) u1)
      })
    )
    
    (map-set member-history
      { member: tx-sender, pool-id: pool-id }
      { total-premiums: premium, total-payouts: u0 }
    )
    
    (var-set total-premiums-collected (+ (var-get total-premiums-collected) premium))
    
    (ok true)
  )
)

(define-public (file-claim
  (pool-id uint)
  (amount uint)
  (description (string-utf8 500))
  (evidence-hash (buff 32))
)
  (let (
    (pool (unwrap! (map-get? insurance-pools { pool-id: pool-id }) ERR-POOL-NOT-FOUND))
    (membership (unwrap! (map-get? pool-members { pool-id: pool-id, member: tx-sender }) ERR-NOT-MEMBER))
    (claim-id (+ (var-get claim-counter) u1))
  )
    (asserts! (get active membership) ERR-NOT-MEMBER)
    (asserts! (< stacks-block-height (get coverage-end membership)) ERR-COVERAGE-EXPIRED)
    (asserts! (<= amount (get coverage-amount pool)) ERR-INVALID-AMOUNT)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    (map-set claims
      { claim-id: claim-id }
      {
        pool-id: pool-id,
        claimant: tx-sender,
        amount: amount,
        description: description,
        evidence-hash: evidence-hash,
        filed-at: stacks-block-height,
        status: CLAIM-PENDING,
        processed-at: u0,
        payout-amount: u0,
        trigger-verified: false
      }
    )
    
    (map-set claim-vote-count
      { claim-id: claim-id }
      { approve-count: u0, reject-count: u0 }
    )
    
    (map-set pool-members
      { pool-id: pool-id, member: tx-sender }
      (merge membership { claims-filed: (+ (get claims-filed membership) u1) })
    )
    
    (var-set claim-counter claim-id)
    (ok claim-id)
  )
)

(define-public (vote-on-claim (claim-id uint) (approve bool))
  (let (
    (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
    (membership (unwrap! (map-get? pool-members { pool-id: (get pool-id claim), member: tx-sender }) ERR-NOT-MEMBER))
    (vote-count (unwrap! (map-get? claim-vote-count { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
    (existing-vote (map-get? claim-votes { claim-id: claim-id, voter: tx-sender }))
  )
    (asserts! (get active membership) ERR-NOT-MEMBER)
    (asserts! (is-eq (get status claim) CLAIM-PENDING) ERR-CLAIM-ALREADY-PROCESSED)
    (asserts! (is-none existing-vote) ERR-ALREADY-MEMBER)
    
    (map-set claim-votes
      { claim-id: claim-id, voter: tx-sender }
      { approved: approve }
    )
    
    (map-set claim-vote-count
      { claim-id: claim-id }
      (if approve
        { approve-count: (+ (get approve-count vote-count) u1), reject-count: (get reject-count vote-count) }
        { approve-count: (get approve-count vote-count), reject-count: (+ (get reject-count vote-count) u1) }
      )
    )
    
    (ok true)
  )
)

(define-public (verify-trigger (claim-id uint) (verified bool))
  (let (
    (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
  )
    (asserts! (is-oracle tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status claim) CLAIM-PENDING) ERR-CLAIM-ALREADY-PROCESSED)
    
    (map-set claims
      { claim-id: claim-id }
      (merge claim { trigger-verified: verified })
    )
    
    (let ((oracle-data (default-to { authorized: false, verifications: u0 } (map-get? pool-oracles { oracle: tx-sender }))))
      (map-set pool-oracles
        { oracle: tx-sender }
        (merge oracle-data { verifications: (+ (get verifications oracle-data) u1) })
      )
    )
    
    (ok true)
  )
)

(define-public (process-claim (claim-id uint) (approve bool))
  (let (
    (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
    (pool (unwrap! (map-get? insurance-pools { pool-id: (get pool-id claim) }) ERR-POOL-NOT-FOUND))
    (vote-count (unwrap! (map-get? claim-vote-count { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
    (history (default-to { total-premiums: u0, total-payouts: u0 } (map-get? member-history { member: (get claimant claim), pool-id: (get pool-id claim) })))
  )
    (asserts! (is-pool-admin (get pool-id claim) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status claim) CLAIM-PENDING) ERR-CLAIM-ALREADY-PROCESSED)
    
    (let ((payout (if (and approve (get trigger-verified claim)) (get amount claim) u0)))
      (map-set claims
        { claim-id: claim-id }
        (merge claim {
          status: (if approve CLAIM-APPROVED CLAIM-REJECTED),
          processed-at: stacks-block-height,
          payout-amount: payout
        })
      )
      
      (if (and approve (> payout u0))
        (begin
          (asserts! (>= (get total-pool pool) payout) ERR-INSUFFICIENT-BALANCE)
          
          ;; In production, transfer STX payout here
          
          (map-set insurance-pools
            { pool-id: (get pool-id claim) }
            (merge pool { total-pool: (- (get total-pool pool) payout) })
          )
          
          (map-set member-history
            { member: (get claimant claim), pool-id: (get pool-id claim) }
            (merge history { total-payouts: (+ (get total-payouts history) payout) })
          )
          
          (map-set claims
            { claim-id: claim-id }
            (merge claim { status: CLAIM-PAID })
          )
          
          (var-set total-claims-paid (+ (var-get total-claims-paid) payout))
          (ok payout)
        )
        (ok u0)
      )
    )
  )
)

(define-public (update-pool-status (pool-id uint) (new-status uint))
  (let (
    (pool (unwrap! (map-get? insurance-pools { pool-id: pool-id }) ERR-POOL-NOT-FOUND))
  )
    (asserts! (is-pool-admin pool-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-status STATUS-CLOSED) ERR-INVALID-STATUS)
    
    (map-set insurance-pools
      { pool-id: pool-id }
      (merge pool { status: new-status })
    )
    
    (ok true)
  )
)

(define-public (add-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set pool-oracles
      { oracle: oracle }
      { authorized: true, verifications: u0 }
    )
    
    (ok true)
  )
)

(define-public (leave-pool (pool-id uint))
  (let (
    (membership (unwrap! (map-get? pool-members { pool-id: pool-id, member: tx-sender }) ERR-NOT-MEMBER))
    (pool (unwrap! (map-get? insurance-pools { pool-id: pool-id }) ERR-POOL-NOT-FOUND))
  )
    (asserts! (get active membership) ERR-NOT-MEMBER)
    (asserts! (> stacks-block-height (get coverage-end membership)) ERR-COVERAGE-EXPIRED)
    
    (map-set pool-members
      { pool-id: pool-id, member: tx-sender }
      (merge membership { active: false })
    )
    
    (map-set insurance-pools
      { pool-id: pool-id }
      (merge pool { member-count: (- (get member-count pool) u1) })
    )
    
    (ok true)
  )
)

;; read only functions
(define-read-only (get-pool (pool-id uint))
  (ok (map-get? insurance-pools { pool-id: pool-id }))
)

(define-read-only (get-membership (pool-id uint) (member principal))
  (ok (map-get? pool-members { pool-id: pool-id, member: member }))
)

(define-read-only (get-claim (claim-id uint))
  (ok (map-get? claims { claim-id: claim-id }))
)

(define-read-only (get-claim-votes (claim-id uint))
  (ok (map-get? claim-vote-count { claim-id: claim-id }))
)

(define-read-only (get-member-history (member principal) (pool-id uint))
  (ok (map-get? member-history { member: member, pool-id: pool-id }))
)

(define-read-only (get-pool-count)
  (ok (var-get pool-counter))
)

(define-read-only (get-claim-count)
  (ok (var-get claim-counter))
)

(define-read-only (get-total-premiums)
  (ok (var-get total-premiums-collected))
)

(define-read-only (get-total-claims-paid)
  (ok (var-get total-claims-paid))
)

(define-read-only (is-pool-member (pool-id uint) (member principal))
  (match (map-get? pool-members { pool-id: pool-id, member: member })
    membership (ok (get active membership))
    (ok false)
  )
)

(define-read-only (check-oracle-status (oracle principal))
  (ok (is-oracle oracle))
)

