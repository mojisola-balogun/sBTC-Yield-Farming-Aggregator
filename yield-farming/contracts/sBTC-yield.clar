;; sBTC Yield Farming Aggregator
;; A robust yield farming aggregator for sBTC with auto-compounding and multi-strategy support

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-strategy-paused (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-already-exists (err u106))
(define-constant err-slippage-exceeded (err u107))

;; Data Variables
(define-data-var protocol-fee-percent uint u250) ;; 2.5% (basis points)
(define-data-var performance-fee-percent uint u1000) ;; 10% on profits
(define-data-var total-value-locked uint u0)
(define-data-var treasury principal contract-owner)
(define-data-var auto-compound-enabled bool true)

;; Data Maps
(define-map strategies
  uint
  {
    name: (string-ascii 50),
    protocol: (string-ascii 30),
    apy: uint,
    tvl: uint,
    risk-score: uint, ;; 1-10
    is-active: bool,
    last-harvest: uint
  }
)

(define-map user-deposits
  {user: principal, strategy-id: uint}
  {
    amount: uint,
    shares: uint,
    deposited-at: uint,
    last-compound: uint,
    earned-rewards: uint
  }
)

(define-map strategy-balances
  uint
  {
    total-deposits: uint,
    total-shares: uint,
    accumulated-rewards: uint
  }
)

(define-map user-total-balance
  principal
  uint
)

(define-map authorized-keepers
  principal
  bool
)

;; Read-only functions
(define-read-only (get-strategy (strategy-id uint))
  (map-get? strategies strategy-id)
)

(define-read-only (get-user-deposit (user principal) (strategy-id uint))
  (map-get? user-deposits {user: user, strategy-id: strategy-id})
)

(define-read-only (get-strategy-balance (strategy-id uint))
  (map-get? strategy-balances strategy-id)
)

(define-read-only (get-user-total-balance (user principal))
  (default-to u0 (map-get? user-total-balance user))
)

(define-read-only (calculate-shares (amount uint) (strategy-id uint))
  (let (
    (balance (default-to {total-deposits: u0, total-shares: u0, accumulated-rewards: u0}
              (map-get? strategy-balances strategy-id)))
    (total-deposits (get total-deposits balance))
    (total-shares (get total-shares balance))
  )
    (if (is-eq total-shares u0)
      amount
      (/ (* amount total-shares) total-deposits)
    )
  )
)

(define-read-only (calculate-withdrawal-amount (shares uint) (strategy-id uint))
  (let (
    (balance (default-to {total-deposits: u0, total-shares: u0, accumulated-rewards: u0}
              (map-get? strategy-balances strategy-id)))
    (total-deposits (get total-deposits balance))
    (total-shares (get total-shares balance))
  )
    (if (is-eq total-shares u0)
      u0
      (/ (* shares total-deposits) total-shares)
    )
  )
)

(define-read-only (get-protocol-fee)
  (var-get protocol-fee-percent)
)

(define-read-only (get-performance-fee)
  (var-get performance-fee-percent)
)

(define-read-only (get-total-value-locked)
  (var-get total-value-locked)
)

(define-read-only (is-keeper (user principal))
  (default-to false (map-get? authorized-keepers user))
)

;; Private functions
(define-private (calculate-fee (amount uint) (fee-percent uint))
  (/ (* amount fee-percent) u10000)
)

;; Public functions - Strategy Management
(define-public (add-strategy 
  (strategy-id uint)
  (name (string-ascii 50))
  (protocol (string-ascii 30))
  (apy uint)
  (risk-score uint)
)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? strategies strategy-id)) err-already-exists)
    (asserts! (<= risk-score u10) err-invalid-amount)
    
    (map-set strategies strategy-id {
      name: name,
      protocol: protocol,
      apy: apy,
      tvl: u0,
      risk-score: risk-score,
      is-active: true,
      last-harvest: block-height
    })
    
    (map-set strategy-balances strategy-id {
      total-deposits: u0,
      total-shares: u0,
      accumulated-rewards: u0
    })
    
    (ok true)
  )
)

(define-public (update-strategy-apy (strategy-id uint) (new-apy uint))
  (let ((strategy (unwrap! (map-get? strategies strategy-id) err-not-found)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set strategies strategy-id (merge strategy {apy: new-apy}))
    (ok true)
  )
)

(define-public (pause-strategy (strategy-id uint))
  (let ((strategy (unwrap! (map-get? strategies strategy-id) err-not-found)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set strategies strategy-id (merge strategy {is-active: false}))
    (ok true)
  )
)

(define-public (unpause-strategy (strategy-id uint))
  (let ((strategy (unwrap! (map-get? strategies strategy-id) err-not-found)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set strategies strategy-id (merge strategy {is-active: true}))
    (ok true)
  )
)

;; Public functions - User Operations
(define-public (deposit (strategy-id uint) (amount uint))
  (let (
    (strategy (unwrap! (map-get? strategies strategy-id) err-not-found))
    (balance (default-to {total-deposits: u0, total-shares: u0, accumulated-rewards: u0}
              (map-get? strategy-balances strategy-id)))
    (shares (calculate-shares amount strategy-id))
    (protocol-fee (calculate-fee amount (var-get protocol-fee-percent)))
    (net-amount (- amount protocol-fee))
    (current-deposit (default-to {amount: u0, shares: u0, deposited-at: u0, 
                                   last-compound: u0, earned-rewards: u0}
                      (map-get? user-deposits {user: tx-sender, strategy-id: strategy-id})))
  )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (get is-active strategy) err-strategy-paused)
    
    ;; Update user deposit
    (map-set user-deposits 
      {user: tx-sender, strategy-id: strategy-id}
      {
        amount: (+ (get amount current-deposit) net-amount),
        shares: (+ (get shares current-deposit) shares),
        deposited-at: (if (is-eq (get amount current-deposit) u0) 
                         block-height 
                         (get deposited-at current-deposit)),
        last-compound: block-height,
        earned-rewards: (get earned-rewards current-deposit)
      }
    )
    
    ;; Update strategy balance
    (map-set strategy-balances strategy-id {
      total-deposits: (+ (get total-deposits balance) net-amount),
      total-shares: (+ (get total-shares balance) shares),
      accumulated-rewards: (get accumulated-rewards balance)
    })
    
    ;; Update user total balance
    (map-set user-total-balance tx-sender 
      (+ (get-user-total-balance tx-sender) net-amount))
    
    ;; Update TVL
    (var-set total-value-locked (+ (var-get total-value-locked) net-amount))
    
    (ok {shares: shares, net-amount: net-amount, fee: protocol-fee})
  )
)

(define-public (withdraw (strategy-id uint) (shares uint))
  (let (
    (strategy (unwrap! (map-get? strategies strategy-id) err-not-found))
    (user-deposit (unwrap! (map-get? user-deposits {user: tx-sender, strategy-id: strategy-id}) 
                   err-not-found))
    (balance (unwrap! (map-get? strategy-balances strategy-id) err-not-found))
    (withdrawal-amount (calculate-withdrawal-amount shares strategy-id))
  )
    (asserts! (>= (get shares user-deposit) shares) err-insufficient-balance)
    (asserts! (> shares u0) err-invalid-amount)
    
    ;; Update user deposit
    (map-set user-deposits 
      {user: tx-sender, strategy-id: strategy-id}
      (merge user-deposit {
        amount: (- (get amount user-deposit) withdrawal-amount),
        shares: (- (get shares user-deposit) shares)
      })
    )
    
    ;; Update strategy balance
    (map-set strategy-balances strategy-id {
      total-deposits: (- (get total-deposits balance) withdrawal-amount),
      total-shares: (- (get total-shares balance) shares),
      accumulated-rewards: (get accumulated-rewards balance)
    })
    
    ;; Update user total balance
    (map-set user-total-balance tx-sender 
      (- (get-user-total-balance tx-sender) withdrawal-amount))
    
    ;; Update TVL
    (var-set total-value-locked (- (var-get total-value-locked) withdrawal-amount))
    
    (ok {amount: withdrawal-amount, shares: shares})
  )
)

(define-public (compound (strategy-id uint))
  (let (
    (strategy (unwrap! (map-get? strategies strategy-id) err-not-found))
    (user-deposit (unwrap! (map-get? user-deposits {user: tx-sender, strategy-id: strategy-id}) 
                   err-not-found))
    (rewards (get earned-rewards user-deposit))
    (performance-fee (calculate-fee rewards (var-get performance-fee-percent)))
    (net-rewards (- rewards performance-fee))
    (new-shares (calculate-shares net-rewards strategy-id))
  )
    (asserts! (get is-active strategy) err-strategy-paused)
    (asserts! (> rewards u0) err-invalid-amount)
    
    ;; Update user deposit with compounded rewards
    (map-set user-deposits 
      {user: tx-sender, strategy-id: strategy-id}
      (merge user-deposit {
        amount: (+ (get amount user-deposit) net-rewards),
        shares: (+ (get shares user-deposit) new-shares),
        last-compound: block-height,
        earned-rewards: u0
      })
    )
    
    (ok {compounded: net-rewards, fee: performance-fee, new-shares: new-shares})
  )
)

(define-public (harvest (strategy-id uint) (reward-amount uint))
  (let ((strategy (unwrap! (map-get? strategies strategy-id) err-not-found)))
    (asserts! (or (is-eq tx-sender contract-owner) (is-keeper tx-sender)) err-unauthorized)
    (asserts! (get is-active strategy) err-strategy-paused)
    
    (map-set strategies strategy-id (merge strategy {last-harvest: block-height}))
    (ok true)
  )
)

;; Admin functions
(define-public (set-protocol-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-amount) ;; Max 10%
    (var-set protocol-fee-percent new-fee)
    (ok true)
  )
)

(define-public (set-performance-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u2000) err-invalid-amount) ;; Max 20%
    (var-set performance-fee-percent new-fee)
    (ok true)
  )
)

(define-public (add-keeper (keeper principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-keepers keeper true)
    (ok true)
  )
)

(define-public (remove-keeper (keeper principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-keepers keeper false)
    (ok true)
  )
)

(define-public (toggle-auto-compound)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set auto-compound-enabled (not (var-get auto-compound-enabled)))
    (ok (var-get auto-compound-enabled))
  )
)