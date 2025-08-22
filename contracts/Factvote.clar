;; title: Factvote
;; Crowdsourced Fake News Voting System

(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-CLAIM-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-VOTED (err u102))
(define-constant ERR-VOTING-ENDED (err u103))
(define-constant ERR-INSUFFICIENT-TOKENS (err u104))
(define-constant ERR-INVALID-VOTE (err u105))
(define-constant ERR-CLAIM-RESOLVED (err u106))

(define-constant VOTING-PERIOD u144)
(define-constant MIN-STAKE u10)
(define-constant REWARD-POOL u1000)
(define-constant CONSENSUS-THRESHOLD u60)

(define-data-var next-claim-id uint u1)
(define-data-var total-claims uint u0)

(define-map claims
  uint
  {
    submitter: principal,
    content: (string-ascii 500),
    stake: uint,
    submission-height: uint,
    total-votes: uint,
    real-votes: uint,
    fake-votes: uint,
    resolved: bool,
    consensus: (optional bool)
  }
)

(define-map votes
  { claim-id: uint, voter: principal }
  { vote: bool, stake: uint, timestamp: uint }
)

(define-map user-tokens
  principal
  uint
)

(define-map user-reputation
  principal
  { correct-votes: uint, total-votes: uint, reputation-score: uint }
)

(define-map user-earnings
  principal
  uint
)

(define-private (get-user-tokens (user principal))
  (default-to u0 (map-get? user-tokens user))
)

(define-private (get-user-reputation (user principal))
  (default-to { correct-votes: u0, total-votes: u0, reputation-score: u50 } 
              (map-get? user-reputation user))
)

(define-private (add-tokens (user principal) (amount uint))
  (let ((current-tokens (get-user-tokens user)))
    (map-set user-tokens user (+ current-tokens amount))
  )
)

(define-private (subtract-tokens (user principal) (amount uint))
  (let ((current-tokens (get-user-tokens user)))
    (if (>= current-tokens amount)
        (begin
          (map-set user-tokens user (- current-tokens amount))
          (ok true)
        )
        ERR-INSUFFICIENT-TOKENS
    )
  )
)

(define-private (update-reputation (user principal) (was-correct bool))
  (let ((current-rep (get-user-reputation user)))
    (let ((new-correct (if was-correct 
                          (+ (get correct-votes current-rep) u1)
                          (get correct-votes current-rep)))
          (new-total (+ (get total-votes current-rep) u1)))
      (let ((new-score (/ (* new-correct u100) new-total)))
        (map-set user-reputation user 
                 { correct-votes: new-correct, 
                   total-votes: new-total, 
                   reputation-score: new-score })
      )
    )
  )
)

(define-public (mint-tokens (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (add-tokens tx-sender amount)
    (ok amount)
  )
)

(define-public (transfer-tokens (recipient principal) (amount uint))
  (begin
    (try! (subtract-tokens tx-sender amount))
    (add-tokens recipient amount)
    (ok amount)
  )
)

(define-public (submit-claim (content (string-ascii 500)) (stake uint))
  (let ((claim-id (var-get next-claim-id))
        (current-height stacks-block-height))
    (begin
      (asserts! (>= stake MIN-STAKE) ERR-INSUFFICIENT-TOKENS)
      (try! (subtract-tokens tx-sender stake))
      (map-set claims claim-id
        {
          submitter: tx-sender,
          content: content,
          stake: stake,
          submission-height: current-height,
          total-votes: u0,
          real-votes: u0,
          fake-votes: u0,
          resolved: false,
          consensus: none
        }
      )
      (var-set next-claim-id (+ claim-id u1))
      (var-set total-claims (+ (var-get total-claims) u1))
      (ok claim-id)
    )
  )
)

(define-public (vote-on-claim (claim-id uint) (is-real bool) (stake uint))
  (let ((claim (unwrap! (map-get? claims claim-id) ERR-CLAIM-NOT-FOUND))
        (current-height stacks-block-height))
    (begin
      (asserts! (is-none (map-get? votes { claim-id: claim-id, voter: tx-sender })) ERR-ALREADY-VOTED)
      (asserts! (not (get resolved claim)) ERR-CLAIM-RESOLVED)
      (asserts! (<= (- current-height (get submission-height claim)) VOTING-PERIOD) ERR-VOTING-ENDED)
      (asserts! (>= stake MIN-STAKE) ERR-INSUFFICIENT-TOKENS)
      (try! (subtract-tokens tx-sender stake))
      
      (map-set votes { claim-id: claim-id, voter: tx-sender }
               { vote: is-real, stake: stake, timestamp: current-height })
      
      (let ((new-total (+ (get total-votes claim) u1))
            (new-real (if is-real (+ (get real-votes claim) u1) (get real-votes claim)))
            (new-fake (if is-real (get fake-votes claim) (+ (get fake-votes claim) u1))))
        (map-set claims claim-id
          (merge claim { total-votes: new-total, real-votes: new-real, fake-votes: new-fake })
        )
      )
      (ok true)
    )
  )
)

(define-public (resolve-claim (claim-id uint))
  (let ((claim (unwrap! (map-get? claims claim-id) ERR-CLAIM-NOT-FOUND))
        (current-height stacks-block-height))
    (begin
      (asserts! (not (get resolved claim)) ERR-CLAIM-RESOLVED)
      (asserts! (> (- current-height (get submission-height claim)) VOTING-PERIOD) ERR-VOTING-ENDED)
      
      (let ((total-votes (get total-votes claim))
            (real-votes (get real-votes claim))
            (fake-votes (get fake-votes claim)))
        (if (> total-votes u0)
            (let ((real-percentage (/ (* real-votes u100) total-votes)))
              (let ((consensus-result (if (>= real-percentage CONSENSUS-THRESHOLD) 
                                        (some true)
                                        (if (<= real-percentage (- u100 CONSENSUS-THRESHOLD))
                                            (some false)
                                            none))))
                (begin
                  (map-set claims claim-id
                    (merge claim { resolved: true, consensus: consensus-result }))
                  (match consensus-result
                    consensus-val (begin (unwrap-panic (distribute-rewards claim-id consensus-val)) true)
                    (begin (refund-stakes claim-id) true)
                  )
                  (ok consensus-result)
                )
              )
            )
            (begin
              (map-set claims claim-id (merge claim { resolved: true, consensus: none }))
              (begin (refund-stakes claim-id) true)
              (ok none)
            )
        )
      )
    )
  )
)

(define-private (distribute-rewards (claim-id uint) (consensus bool))
  (let ((claim (unwrap-panic (map-get? claims claim-id))))
    (begin
      (reward-submitter (get submitter claim) (get stake claim) consensus)
      (ok true)
    )
  )
)

(define-private (reward-submitter (submitter principal) (original-stake uint) (consensus-matches-majority bool))
  (if consensus-matches-majority
      (add-tokens submitter (+ original-stake (/ REWARD-POOL u4)))
      (add-tokens submitter u0)
  )
)

(define-private (reward-voters (claim-id uint) (consensus bool))
  (ok true)
)

(define-private (refund-stakes (claim-id uint))
  (let ((claim (unwrap-panic (map-get? claims claim-id))))
    (add-tokens (get submitter claim) (get stake claim))
  )
)

(define-public (get-claim (claim-id uint))
  (ok (map-get? claims claim-id))
)

(define-public (get-vote (claim-id uint) (voter principal))
  (ok (map-get? votes { claim-id: claim-id, voter: voter }))
)

(define-public (get-user-stats (user principal))
  (ok {
    tokens: (get-user-tokens user),
    reputation: (get-user-reputation user),
    earnings: (default-to u0 (map-get? user-earnings user))
  })
)

(define-public (get-claim-status (claim-id uint))
  (match (map-get? claims claim-id)
    claim (let ((current-height stacks-block-height)
                (submission-height (get submission-height claim)))
            (ok {
              active: (and (not (get resolved claim)) 
                          (<= (- current-height submission-height) VOTING-PERIOD)),
              time-remaining: (if (<= (- current-height submission-height) VOTING-PERIOD)
                                (- VOTING-PERIOD (- current-height submission-height))
                                u0),
              can-resolve: (and (not (get resolved claim))
                              (> (- current-height submission-height) VOTING-PERIOD))
            }))
    (err ERR-CLAIM-NOT-FOUND)
  )
)

(define-read-only (get-contract-stats)
  {
    total-claims: (var-get total-claims),
    voting-period: VOTING-PERIOD,
    min-stake: MIN-STAKE,
    consensus-threshold: CONSENSUS-THRESHOLD,
    reward-pool: REWARD-POOL
  }
)

(define-public (batch-resolve-claims (claim-ids (list 10 uint)))
  (ok (map resolve-claim claim-ids))
)

(define-public (emergency-pause)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok true)
  )
)

(define-public (update-consensus-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (and (<= new-threshold u100) (>= new-threshold u50)) ERR-INVALID-VOTE)
    (ok true)
  )
)

(define-public (get-active-claims)
  (ok (filter is-claim-active (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10)))
)

(define-private (is-claim-active (claim-id uint))
  (match (map-get? claims claim-id)
    claim (and (not (get resolved claim))
              (<= (- stacks-block-height (get submission-height claim)) VOTING-PERIOD))
    false
  )
)

(define-public (slash-malicious-voter (claim-id uint) (voter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (match (map-get? votes { claim-id: claim-id, voter: voter })
      vote-data (begin
                  (map-delete votes { claim-id: claim-id, voter: voter })
                  (ok true))
      ERR-CLAIM-NOT-FOUND
    )
  )
)

(define-public (withdraw-earnings)
  (let ((earnings (default-to u0 (map-get? user-earnings tx-sender))))
    (if (> earnings u0)
        (begin
          (map-set user-earnings tx-sender u0)
          (add-tokens tx-sender earnings)
          (ok earnings))
        (ok u0)
    )
  )
)

(mint-tokens u10000)
