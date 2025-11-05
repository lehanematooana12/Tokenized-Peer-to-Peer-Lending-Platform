(define-constant ERR_INVALID_USER (err u600))
(define-constant ERR_INVALID_VOLATILITY (err u601))
(define-constant ERR_INVALID_RATIO (err u602))

(define-constant BASE_COLLATERAL_RATIO u15000)
(define-constant MIN_COLLATERAL_RATIO u11000)
(define-constant MAX_COLLATERAL_RATIO u20000)
(define-constant PERFORMANCE_WEIGHT u40)
(define-constant VOLATILITY_WEIGHT u60)

(define-data-var market-volatility uint u100)

(define-map borrower-performance principal {
  repayment-score: uint,
  consistency-score: uint,
  last-updated: uint
})

(define-map optimized-ratios principal {
  current-ratio: uint,
  discount-earned: uint,
  calculated-at: uint
})

(define-read-only (get-market-volatility)
  (var-get market-volatility)
)

(define-read-only (get-borrower-performance (borrower principal))
  (map-get? borrower-performance borrower)
)

(define-read-only (get-optimized-ratio (borrower principal))
  (map-get? optimized-ratios borrower)
)

(define-read-only (calculate-performance-adjustment (repayment-score uint) (consistency-score uint))
  (let (
    (avg-score (/ (+ repayment-score consistency-score) u2))
    (discount (if (>= avg-score u90) u3000
      (if (>= avg-score u80) u2000
        (if (>= avg-score u70) u1000 u0))))
  )
  discount)
)

(define-read-only (calculate-volatility-premium (volatility uint))
  (if (>= volatility u200) u4000
    (if (>= volatility u150) u3000
      (if (>= volatility u100) u2000 u0)))
)

(define-read-only (compute-ratio-for-scores (repayment-score uint) (consistency-score uint))
  (let (
    (volatility (get-market-volatility))
    (perf-adjustment (calculate-performance-adjustment repayment-score consistency-score))
    (vol-premium (calculate-volatility-premium volatility))
    (adjusted-ratio (+ (- BASE_COLLATERAL_RATIO perf-adjustment) vol-premium))
  )
  (if (< adjusted-ratio MIN_COLLATERAL_RATIO) MIN_COLLATERAL_RATIO
    (if (> adjusted-ratio MAX_COLLATERAL_RATIO) MAX_COLLATERAL_RATIO adjusted-ratio)))
)

(define-public (update-borrower-performance (borrower principal) (repayment-score uint) (consistency-score uint))
  (let (
    (optimal-ratio (compute-ratio-for-scores repayment-score consistency-score))
    (discount (if (> BASE_COLLATERAL_RATIO optimal-ratio) (- BASE_COLLATERAL_RATIO optimal-ratio) u0))
  )
    (asserts! (and (<= repayment-score u100) (<= consistency-score u100)) ERR_INVALID_USER)
    (map-set borrower-performance borrower {
      repayment-score: repayment-score,
      consistency-score: consistency-score,
      last-updated: stacks-block-height
    })
    (map-set optimized-ratios borrower {
      current-ratio: optimal-ratio,
      discount-earned: discount,
      calculated-at: stacks-block-height
    })
    (ok optimal-ratio)
  )
  
)

(define-public (refresh-ratio (borrower principal))
  (let (
    (perf (default-to {repayment-score: u50, consistency-score: u50, last-updated: u0}
                      (get-borrower-performance borrower)))
    (optimal-ratio (compute-ratio-for-scores (get repayment-score perf) (get consistency-score perf)))
    (discount (if (> BASE_COLLATERAL_RATIO optimal-ratio) (- BASE_COLLATERAL_RATIO optimal-ratio) u0))
  )
    (map-set optimized-ratios borrower {
      current-ratio: optimal-ratio,
      discount-earned: discount,
      calculated-at: stacks-block-height
    })
    (ok optimal-ratio)
  )
)

(define-public (set-market-volatility (new-volatility uint))
  (begin
    (asserts! (<= new-volatility u500) ERR_INVALID_VOLATILITY)
    (var-set market-volatility new-volatility)
    (ok new-volatility)
  )
)
