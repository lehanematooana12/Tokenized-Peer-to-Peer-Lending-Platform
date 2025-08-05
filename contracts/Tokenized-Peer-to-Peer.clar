(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_LOAN_NOT_FOUND (err u101))
(define-constant ERR_LOAN_ALREADY_EXISTS (err u102))
(define-constant ERR_INSUFFICIENT_FUNDS (err u103))
(define-constant ERR_LOAN_NOT_ACTIVE (err u104))
(define-constant ERR_LOAN_ALREADY_REPAID (err u105))
(define-constant ERR_INVALID_AMOUNT (err u106))
(define-constant ERR_INVALID_DURATION (err u107))
(define-constant ERR_INVALID_INTEREST (err u108))
(define-constant ERR_LOAN_NOT_DUE (err u109))
(define-constant ERR_ALREADY_FUNDED (err u110))

(define-data-var loan-id-counter uint u0)
(define-data-var platform-fee-rate uint u250)

(define-map loan-requests
  uint
  {
    borrower: principal,
    amount: uint,
    interest-rate: uint,
    duration-blocks: uint,
    collateral: uint,
    status: (string-ascii 20),
    created-at: uint
  }
)

(define-map active-loans
  uint
  {
    lender: principal,
    borrower: principal,
    principal-amount: uint,
    interest-rate: uint,
    start-block: uint,
    end-block: uint,
    collateral: uint,
    repaid: bool,
    defaulted: bool
  }
)

(define-map user-balances principal uint)
(define-map user-collateral principal uint)
(define-map loan-payments uint uint)

(define-read-only (get-loan-request (loan-id uint))
  (map-get? loan-requests loan-id)
)

(define-read-only (get-active-loan (loan-id uint))
  (map-get? active-loans loan-id)
)

(define-read-only (get-user-balance (user principal))
  (default-to u0 (map-get? user-balances user))
)

(define-read-only (get-user-collateral (user principal))
  (default-to u0 (map-get? user-collateral user))
)

(define-read-only (get-loan-counter)
  (var-get loan-id-counter)
)

(define-read-only (calculate-interest (principal-amount uint) (interest-rate uint) (blocks-elapsed uint))
  (let ((annual-blocks u52560))
    (/ (* (* principal-amount interest-rate) blocks-elapsed) (* u10000 annual-blocks))
  )
)

(define-read-only (calculate-penalty (principal-amount uint) (blocks-overdue uint))
  (let ((penalty-rate u500))
    (/ (* (* principal-amount penalty-rate) blocks-overdue) (* u10000 u52560))
  )
)

(define-read-only (get-total-repayment (loan-id uint))
  (match (get-active-loan loan-id)
    loan-data
    (let (
      (current-block stacks-block-height)
      (blocks-elapsed (- current-block (get start-block loan-data)))
      (interest (calculate-interest (get principal-amount loan-data) (get interest-rate loan-data) blocks-elapsed))
      (penalty (if (> current-block (get end-block loan-data))
                  (calculate-penalty (get principal-amount loan-data) (- current-block (get end-block loan-data)))
                  u0))
    )
    (ok (+ (get principal-amount loan-data) interest penalty)))
    ERR_LOAN_NOT_FOUND
  )
)

(define-public (deposit (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set user-balances tx-sender (+ (get-user-balance tx-sender) amount))
    (ok amount)
  )
)

(define-public (withdraw (amount uint))
  (let ((current-balance (get-user-balance tx-sender)))
    (asserts! (>= current-balance amount) ERR_INSUFFICIENT_FUNDS)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (map-set user-balances tx-sender (- current-balance amount))
    (ok amount)
  )
)

(define-public (deposit-collateral (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set user-collateral tx-sender (+ (get-user-collateral tx-sender) amount))
    (ok amount)
  )
)

(define-public (create-loan-request (amount uint) (interest-rate uint) (duration-blocks uint) (collateral uint))
  (let ((new-loan-id (+ (var-get loan-id-counter) u1)))
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (and (>= interest-rate u100) (<= interest-rate u5000)) ERR_INVALID_INTEREST)
    (asserts! (and (>= duration-blocks u144) (<= duration-blocks u5256000)) ERR_INVALID_DURATION)
    (asserts! (>= (get-user-collateral tx-sender) collateral) ERR_INSUFFICIENT_FUNDS)
    (asserts! (is-none (get-loan-request new-loan-id)) ERR_LOAN_ALREADY_EXISTS)
    
    (map-set loan-requests new-loan-id {
      borrower: tx-sender,
      amount: amount,
      interest-rate: interest-rate,
      duration-blocks: duration-blocks,
      collateral: collateral,
      status: "pending",
      created-at: stacks-block-height
    })
    
    (var-set loan-id-counter new-loan-id)
    (ok new-loan-id)
  )
)

(define-public (fund-loan (loan-id uint))
  (match (get-loan-request loan-id)
    loan-request
    (let (
      (lender-balance (get-user-balance tx-sender))
      (loan-amount (get amount loan-request))
      (end-block (+ stacks-block-height (get duration-blocks loan-request)))
    )
      (asserts! (is-eq (get status loan-request) "pending") ERR_LOAN_NOT_ACTIVE)
      (asserts! (>= lender-balance loan-amount) ERR_INSUFFICIENT_FUNDS)
      (asserts! (not (is-eq tx-sender (get borrower loan-request))) ERR_NOT_AUTHORIZED)
      
      (map-set user-balances tx-sender (- lender-balance loan-amount))
      (map-set user-balances (get borrower loan-request) (+ (get-user-balance (get borrower loan-request)) loan-amount))
      
      (map-set active-loans loan-id {
        lender: tx-sender,
        borrower: (get borrower loan-request),
        principal-amount: loan-amount,
        interest-rate: (get interest-rate loan-request),
        start-block: stacks-block-height,
        end-block: end-block,
        collateral: (get collateral loan-request),
        repaid: false,
        defaulted: false
      })
      
      (map-set loan-requests loan-id (merge loan-request { status: "funded" }))
      (ok loan-id)
    )
    ERR_LOAN_NOT_FOUND
  )
)

(define-public (repay-loan (loan-id uint))
  (match (get-active-loan loan-id)
    loan-data
    (let (
      (borrower-balance (get-user-balance tx-sender))
      (total-repayment (unwrap! (get-total-repayment loan-id) ERR_LOAN_NOT_FOUND))
      (platform-fee (/ (* total-repayment (var-get platform-fee-rate)) u10000))
      (lender-payment (- total-repayment platform-fee))
    )
      (asserts! (is-eq tx-sender (get borrower loan-data)) ERR_NOT_AUTHORIZED)
      (asserts! (not (get repaid loan-data)) ERR_LOAN_ALREADY_REPAID)
      (asserts! (>= borrower-balance total-repayment) ERR_INSUFFICIENT_FUNDS)
      
      (map-set user-balances tx-sender (- borrower-balance total-repayment))
      (map-set user-balances (get lender loan-data) (+ (get-user-balance (get lender loan-data)) lender-payment))
      (map-set user-balances CONTRACT_OWNER (+ (get-user-balance CONTRACT_OWNER) platform-fee))
      
      (map-set user-collateral tx-sender (+ (get-user-collateral tx-sender) (get collateral loan-data)))
      
      (map-set active-loans loan-id (merge loan-data { repaid: true }))
      (map-set loan-payments loan-id total-repayment)
      (ok total-repayment)
    )
    ERR_LOAN_NOT_FOUND
  )
)

(define-public (liquidate-loan (loan-id uint))
  (match (get-active-loan loan-id)
    loan-data
    (let (
      (current-block stacks-block-height)
      (grace-period u1440)
    )
      (asserts! (is-eq tx-sender (get lender loan-data)) ERR_NOT_AUTHORIZED)
      (asserts! (not (get repaid loan-data)) ERR_LOAN_ALREADY_REPAID)
      (asserts! (not (get defaulted loan-data)) ERR_LOAN_NOT_ACTIVE)
      (asserts! (> current-block (+ (get end-block loan-data) grace-period)) ERR_LOAN_NOT_DUE)
      
      (map-set user-balances tx-sender (+ (get-user-balance tx-sender) (get collateral loan-data)))
      (map-set user-collateral (get borrower loan-data) (- (get-user-collateral (get borrower loan-data)) (get collateral loan-data)))
      
      (map-set active-loans loan-id (merge loan-data { defaulted: true }))
      (ok (get collateral loan-data))
    )
    ERR_LOAN_NOT_FOUND
  )
)

(define-public (set-platform-fee (new-fee-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (<= new-fee-rate u1000) ERR_INVALID_AMOUNT)
    (var-set platform-fee-rate new-fee-rate)
    (ok new-fee-rate)
  )
)

(define-public (cancel-loan-request (loan-id uint))
  (match (get-loan-request loan-id)
    loan-request
    (begin
      (asserts! (is-eq tx-sender (get borrower loan-request)) ERR_NOT_AUTHORIZED)
      (asserts! (is-eq (get status loan-request) "pending") ERR_LOAN_NOT_ACTIVE)
      (map-set loan-requests loan-id (merge loan-request { status: "cancelled" }))
      (ok loan-id)
    )
    ERR_LOAN_NOT_FOUND
  )
)
