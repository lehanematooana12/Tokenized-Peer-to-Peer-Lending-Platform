(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_INVALID_SCORE (err u200))
(define-constant ERR_USER_NOT_FOUND (err u201))

(define-constant MIN_CREDIT_SCORE u300)
(define-constant MAX_CREDIT_SCORE u850)
(define-constant DEFAULT_CREDIT_SCORE u600)

(define-map user-credit-scores principal uint)
(define-map user-loan-history principal {
  total-loans: uint,
  repaid-loans: uint,
  defaulted-loans: uint,
  total-amount-borrowed: uint,
  total-amount-repaid: uint,
  avg-repayment-time: uint,
  last-loan-date: uint
})

(define-map loan-ratings uint {
  rating: uint,
  risk-level: (string-ascii 10),
  recommended-rate: uint
})

(define-read-only (get-credit-score (user principal))
  (default-to DEFAULT_CREDIT_SCORE (map-get? user-credit-scores user))
)

(define-read-only (get-loan-history (user principal))
  (map-get? user-loan-history user)
)

(define-read-only (get-loan-rating (loan-id uint))
  (map-get? loan-ratings loan-id)
)

(define-read-only (calculate-credit-score (user principal))
  (match (get-loan-history user)
    history
    (let (
      (total-loans (get total-loans history))
      (repaid-loans (get repaid-loans history))
      (defaulted-loans (get defaulted-loans history))
      (repayment-ratio (if (> total-loans u0) (/ (* repaid-loans u100) total-loans) u0))
      (default-penalty (if (> total-loans u0) (* defaulted-loans u50) u0))
      (experience-bonus (if (> total-loans u5) u50 (* total-loans u10)))
    )
    (let (
      (base-score (+ u500 experience-bonus))
      (repayment-score (+ base-score (/ (* repayment-ratio u2) u1)))
      (final-score (if (> repayment-score default-penalty) (- repayment-score default-penalty) MIN_CREDIT_SCORE))
    )
    (if (> final-score MAX_CREDIT_SCORE) MAX_CREDIT_SCORE final-score)))
    DEFAULT_CREDIT_SCORE
  )
)

(define-read-only (get-risk-level (score uint))
  (if (>= score u750) "excellent"
    (if (>= score u700) "good"
      (if (>= score u650) "fair"
        (if (>= score u600) "poor"
          "high-risk"))))
)

(define-read-only (get-recommended-rate (score uint))
  (if (>= score u750) u800
    (if (>= score u700) u1000
      (if (>= score u650) u1200
        (if (>= score u600) u1500
          u2000))))
)

(define-public (update-loan-history (borrower principal) (loan-amount uint) (is-repaid bool) (repayment-time uint))
  (let (
    (current-history (default-to {
      total-loans: u0,
      repaid-loans: u0,
      defaulted-loans: u0,
      total-amount-borrowed: u0,
      total-amount-repaid: u0,
      avg-repayment-time: u0,
      last-loan-date: u0
    } (get-loan-history borrower)))
    (new-total-loans (+ (get total-loans current-history) u1))
    (new-repaid-loans (if is-repaid (+ (get repaid-loans current-history) u1) (get repaid-loans current-history)))
    (new-defaulted-loans (if is-repaid (get defaulted-loans current-history) (+ (get defaulted-loans current-history) u1)))
    (new-total-borrowed (+ (get total-amount-borrowed current-history) loan-amount))
    (new-total-repaid (if is-repaid (+ (get total-amount-repaid current-history) loan-amount) (get total-amount-repaid current-history)))
    (new-avg-time (if is-repaid (/ (+ (* (get avg-repayment-time current-history) (get repaid-loans current-history)) repayment-time) new-repaid-loans) (get avg-repayment-time current-history)))
  )
  (begin
    (map-set user-loan-history borrower {
      total-loans: new-total-loans,
      repaid-loans: new-repaid-loans,
      defaulted-loans: new-defaulted-loans,
      total-amount-borrowed: new-total-borrowed,
      total-amount-repaid: new-total-repaid,
      avg-repayment-time: new-avg-time,
      last-loan-date: stacks-block-height
    })
    (map-set user-credit-scores borrower (calculate-credit-score borrower))
    (ok true)
  )))

(define-public (rate-loan (loan-id uint) (borrower principal))
  (let (
    (score (get-credit-score borrower))
    (risk (get-risk-level score))
    (rate (get-recommended-rate score))
  )
  (begin
    (map-set loan-ratings loan-id {
      rating: score,
      risk-level: risk,
      recommended-rate: rate
    })
    (ok { score: score, risk: risk, rate: rate })
  ))
)
