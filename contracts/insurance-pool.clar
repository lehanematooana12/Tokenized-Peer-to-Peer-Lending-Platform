(define-constant ERR_NOT_AUTHORIZED (err u300))
(define-constant ERR_INSUFFICIENT_POOL (err u301))
(define-constant ERR_INVALID_AMOUNT (err u302))
(define-constant ERR_CLAIM_NOT_FOUND (err u303))
(define-constant ERR_CLAIM_ALREADY_PROCESSED (err u304))

(define-constant MIN_PREMIUM_RATE u50)
(define-constant MAX_PREMIUM_RATE u500)
(define-constant MAX_COVERAGE_PERCENT u7500)

(define-data-var total-pool-balance uint u0)
(define-data-var claim-id-counter uint u0)
(define-data-var base-premium-rate uint u100)

(define-map pool-contributors principal uint)
(define-map loan-coverage uint { 
  loan-id: uint, 
  lender: principal, 
  amount: uint, 
  premium-paid: uint 
})
(define-map insurance-claims uint {
  loan-id: uint,
  claimant: principal,
  amount: uint,
  status: (string-ascii 10),
  created-at: uint
})

(define-read-only (get-pool-balance)
  (var-get total-pool-balance)
)

(define-read-only (get-contributor-balance (contributor principal))
  (default-to u0 (map-get? pool-contributors contributor))
)

(define-read-only (get-loan-coverage (loan-id uint))
  (map-get? loan-coverage loan-id)
)

(define-read-only (calculate-premium (loan-amount uint))
  (/ (* loan-amount (var-get base-premium-rate)) u10000)
)

(define-read-only (calculate-coverage (loan-amount uint))
  (let ((coverage (/ (* loan-amount MAX_COVERAGE_PERCENT) u10000))
        (pool-balance (var-get total-pool-balance)))
    (if (< coverage pool-balance) coverage pool-balance)
  )
)

(define-public (contribute-to-pool (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set pool-contributors tx-sender (+ (get-contributor-balance tx-sender) amount))
    (var-set total-pool-balance (+ (var-get total-pool-balance) amount))
    (ok amount)
  )
)

(define-public (purchase-insurance (loan-id uint) (loan-amount uint))
  (let (
    (premium (calculate-premium loan-amount))
    (coverage-amount (calculate-coverage loan-amount))
  )
    (asserts! (> loan-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= (var-get total-pool-balance) coverage-amount) ERR_INSUFFICIENT_POOL)
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    (map-set loan-coverage loan-id {
      loan-id: loan-id,
      lender: tx-sender,
      amount: coverage-amount,
      premium-paid: premium
    })
    (var-set total-pool-balance (+ (var-get total-pool-balance) premium))
    (ok { coverage: coverage-amount, premium: premium })
  )
)

(define-public (file-claim (loan-id uint))
  (match (get-loan-coverage loan-id)
    coverage-data
    (let ((new-claim-id (+ (var-get claim-id-counter) u1)))
      (asserts! (is-eq tx-sender (get lender coverage-data)) ERR_NOT_AUTHORIZED)
      (map-set insurance-claims new-claim-id {
        loan-id: loan-id,
        claimant: tx-sender,
        amount: (get amount coverage-data),
        status: "pending",
        created-at: stacks-block-height
      })
      (var-set claim-id-counter new-claim-id)
      (ok new-claim-id)
    )
    ERR_CLAIM_NOT_FOUND
  )
)

(define-public (process-claim (claim-id uint))
  (match (map-get? insurance-claims claim-id)
    claim-data
    (begin
      (asserts! (is-eq (get status claim-data) "pending") ERR_CLAIM_ALREADY_PROCESSED)
      (asserts! (>= (var-get total-pool-balance) (get amount claim-data)) ERR_INSUFFICIENT_POOL)
      (try! (as-contract (stx-transfer? (get amount claim-data) tx-sender (get claimant claim-data))))
      (var-set total-pool-balance (- (var-get total-pool-balance) (get amount claim-data)))
      (map-set insurance-claims claim-id (merge claim-data { status: "approved" }))
      (ok (get amount claim-data))
    )
    ERR_CLAIM_NOT_FOUND
  )
)
