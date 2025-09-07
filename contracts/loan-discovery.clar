(define-constant ERR_INVALID_CATEGORY (err u400))
(define-constant ERR_INVALID_FILTERS (err u401))
(define-constant ERR_LOAN_NOT_ELIGIBLE (err u402))

(define-constant CATEGORY_HIGH_YIELD "high-yield")
(define-constant CATEGORY_LOW_RISK "low-risk")
(define-constant CATEGORY_SHORT_TERM "short-term")
(define-constant CATEGORY_FEATURED "featured")

(define-map loan-categories uint (string-ascii 10))
(define-map category-stats (string-ascii 10) {
  total-loans: uint,
  avg-amount: uint,
  avg-interest: uint,
  success-rate: uint
})

(define-map featured-loans uint {
  loan-id: uint,
  score: uint,
  featured-at: uint
})

(define-read-only (categorize-loan (loan-id uint) (amount uint) (interest-rate uint) (duration uint))
  (if (>= interest-rate u1500) CATEGORY_HIGH_YIELD
    (if (<= interest-rate u800) CATEGORY_LOW_RISK
      (if (<= duration u4320) CATEGORY_SHORT_TERM
        CATEGORY_FEATURED)))
)

(define-read-only (get-loans-by-category (category (string-ascii 10)) (limit uint))
  (let ((stats (default-to {total-loans: u0, avg-amount: u0, avg-interest: u0, success-rate: u0} 
                           (map-get? category-stats category))))
    {
      category: category,
      total-loans: (get total-loans stats),
      avg-return: (get avg-interest stats),
      success-rate: (get success-rate stats)
    }
  )
)

(define-read-only (filter-loans (min-amount uint) (max-amount uint) (min-interest uint) (max-interest uint))
  (if (and (<= min-amount max-amount) (<= min-interest max-interest))
    (ok {
      min-amount: min-amount,
      max-amount: max-amount,
      min-interest: min-interest,
      max-interest: max-interest,
      valid: true
    })
    ERR_INVALID_FILTERS
  )
)

(define-read-only (calculate-loan-score (amount uint) (interest-rate uint) (duration uint) (collateral uint))
  (let (
    (amount-score (/ amount u100000))
    (interest-score (/ interest-rate u10))
    (duration-score (if (<= duration u8760) u100 (- u150 (/ duration u8760))))
    (collateral-score (if (> collateral amount) u50 u0))
  )
    (+ amount-score interest-score duration-score collateral-score)
  )
)

(define-read-only (get-featured-loans (limit uint))
  (let ((featured-count (if (> limit u10) u10 limit)))
    {
      featured-count: featured-count,
      last-updated: stacks-block-height,
      refresh-needed: false
    }
  )
)

(define-public (add-to-category (loan-id uint) (amount uint) (interest-rate uint) (duration uint))
  (let (
    (category (categorize-loan loan-id amount interest-rate duration))
    (current-stats (default-to {total-loans: u0, avg-amount: u0, avg-interest: u0, success-rate: u95} 
                               (map-get? category-stats category)))
    (new-total (+ (get total-loans current-stats) u1))
    (new-avg-amount (/ (+ (* (get avg-amount current-stats) (get total-loans current-stats)) amount) new-total))
    (new-avg-interest (/ (+ (* (get avg-interest current-stats) (get total-loans current-stats)) interest-rate) new-total))
  )
    (map-set loan-categories loan-id category)
    (map-set category-stats category {
      total-loans: new-total,
      avg-amount: new-avg-amount,
      avg-interest: new-avg-interest,
      success-rate: (get success-rate current-stats)
    })
    (ok category)
  )
)

(define-public (feature-loan (loan-id uint) (amount uint) (interest-rate uint) (duration uint) (collateral uint))
  (let ((score (calculate-loan-score amount interest-rate duration collateral)))
    (asserts! (> score u200) ERR_LOAN_NOT_ELIGIBLE)
    (map-set featured-loans loan-id {
      loan-id: loan-id,
      score: score,
      featured-at: stacks-block-height
    })
    (ok score)
  )
)
