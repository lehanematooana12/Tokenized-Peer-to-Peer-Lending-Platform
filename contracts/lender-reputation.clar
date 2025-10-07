(define-constant ERR_NOT_AUTHORIZED (err u500))
(define-constant ERR_INVALID_TIER (err u501))
(define-constant ERR_COOLDOWN_ACTIVE (err u502))

(define-constant TIER_BRONZE "bronze")
(define-constant TIER_SILVER "silver")
(define-constant TIER_GOLD "gold")
(define-constant TIER_PLATINUM "platinum")

(define-constant POINTS_PER_LOAN u10)
(define-constant BONUS_DIVERSIFICATION u25)
(define-constant BONUS_LIQUIDITY u15)
(define-constant STREAK_MULTIPLIER u2)

(define-map lender-profiles principal {
  total-funded: uint,
  active-loans: uint,
  completed-loans: uint,
  reputation-points: uint,
  tier: (string-ascii 10),
  last-funded-at: uint,
  current-streak: uint,
  fee-discount: uint
})

(define-map tier-benefits (string-ascii 10) {
  min-points: uint,
  fee-discount: uint,
  max-concurrent-loans: uint,
  priority-access: bool
})

(define-map lender-achievements principal (list 10 (string-ascii 20)))

(define-read-only (get-lender-profile (lender principal))
  (default-to {
    total-funded: u0,
    active-loans: u0,
    completed-loans: u0,
    reputation-points: u0,
    tier: TIER_BRONZE,
    last-funded-at: u0,
    current-streak: u0,
    fee-discount: u0
  } (map-get? lender-profiles lender))
)

(define-read-only (get-tier-benefits (tier (string-ascii 10)))
  (map-get? tier-benefits tier)
)

(define-read-only (calculate-tier (points uint))
  (if (>= points u1000) TIER_PLATINUM
    (if (>= points u500) TIER_GOLD
      (if (>= points u200) TIER_SILVER
        TIER_BRONZE)))
)

(define-read-only (get-fee-discount (lender principal))
  (get fee-discount (get-lender-profile lender))
)

(define-public (record-loan-funded (lender principal) (loan-amount uint))
  (let (
    (profile (get-lender-profile lender))
    (base-points POINTS_PER_LOAN)
    (streak-bonus (if (> (get current-streak profile) u4) (* base-points STREAK_MULTIPLIER) u0))
    (total-points (+ base-points streak-bonus))
    (new-points (+ (get reputation-points profile) total-points))
    (new-tier (calculate-tier new-points))
    (tier-data (unwrap! (get-tier-benefits new-tier) ERR_INVALID_TIER))
  )
    (map-set lender-profiles lender {
      total-funded: (+ (get total-funded profile) loan-amount),
      active-loans: (+ (get active-loans profile) u1),
      completed-loans: (get completed-loans profile),
      reputation-points: new-points,
      tier: new-tier,
      last-funded-at: stacks-block-height,
      current-streak: (+ (get current-streak profile) u1),
      fee-discount: (get fee-discount tier-data)
    })
    (ok new-points)
  )
)

(define-public (record-loan-completed (lender principal))
  (let ((profile (get-lender-profile lender)))
    (map-set lender-profiles lender (merge profile {
      active-loans: (- (get active-loans profile) u1),
      completed-loans: (+ (get completed-loans profile) u1)
    }))
    (ok true)
  )
)

(define-public (initialize-tiers)
  (begin
    (map-set tier-benefits TIER_BRONZE { min-points: u0, fee-discount: u0, max-concurrent-loans: u5, priority-access: false })
    (map-set tier-benefits TIER_SILVER { min-points: u200, fee-discount: u50, max-concurrent-loans: u15, priority-access: false })
    (map-set tier-benefits TIER_GOLD { min-points: u500, fee-discount: u100, max-concurrent-loans: u30, priority-access: true })
    (map-set tier-benefits TIER_PLATINUM { min-points: u1000, fee-discount: u150, max-concurrent-loans: u100, priority-access: true })
    (ok true)
  )
)