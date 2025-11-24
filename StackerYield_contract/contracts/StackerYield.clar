;; title: StackerYield
;; version: 1.0.0
;; summary: AMM for tokenized Bitcoin stacking rewards
;; description: Provides synthetic yield derivatives and instant STX liquidity
;;              by tokenizing stacking rewards and enabling trading

;; traits
;;

;; token definitions
;; sySTX - Synthetic Stacked STX token representing stacking position
(define-fungible-token sySTX)
;; YIELD - Yield derivative token representing future stacking rewards
(define-fungible-token YIELD)

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INSUFFICIENT-BALANCE (err u101))
(define-constant ERR-INVALID-AMOUNT (err u102))
(define-constant ERR-POOL-EMPTY (err u103))
(define-constant ERR-SLIPPAGE-TOO-HIGH (err u104))
(define-constant ERR-ALREADY-STAKING (err u105))
(define-constant ERR-NOT-STAKING (err u106))
(define-constant ERR-LOCKUP-NOT-EXPIRED (err u107))
(define-constant ERR-ZERO-AMOUNT (err u108))
(define-constant ERR-INVALID-POOL (err u109))

;; Protocol fee: 0.3% (30 basis points)
(define-constant PROTOCOL-FEE u30)
(define-constant FEE-DENOMINATOR u10000)

;; Minimum lockup period in blocks (approximately 2 weeks)
(define-constant MIN-LOCKUP-BLOCKS u2016)

;; Yield rate per cycle (approximate 5% APY distributed per cycle)
(define-constant YIELD-RATE-PER-CYCLE u50) ;; 0.5% per cycle in basis points
(define-constant CYCLE-LENGTH u2100) ;; Approximately 2 weeks in blocks

;; data vars
(define-data-var total-stx-locked uint u0)
(define-data-var total-yield-distributed uint u0)
(define-data-var current-cycle uint u0)
(define-data-var protocol-treasury uint u0)
(define-data-var is-paused bool false)

;; AMM Pool reserves
(define-data-var stx-reserve uint u0)
(define-data-var systx-reserve uint u0)
(define-data-var yield-stx-reserve uint u0)
(define-data-var yield-token-reserve uint u0)

;; data maps
;; User staking positions
(define-map staking-positions
    principal
    {
        amount: uint,
        start-block: uint,
        lockup-blocks: uint,
        accumulated-yield: uint
    }
)

;; User yield claims
(define-map yield-claims
    { user: principal, cycle: uint }
    { claimed: bool, amount: uint }
)

;; Liquidity provider positions
(define-map lp-positions
    { provider: principal, pool: (string-ascii 10) }
    { liquidity: uint }
)

;; Pool total liquidity tracking
(define-map pool-liquidity
    (string-ascii 10)
    uint
)

;; public functions

;; Deposit STX and receive sySTX tokens (1:1 initially)
(define-public (deposit-stx (amount uint))
    (begin
        (asserts! (not (var-get is-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (> amount u0) ERR-ZERO-AMOUNT)

        ;; Transfer STX to contract
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

        ;; Mint sySTX tokens to user
        (try! (ft-mint? sySTX amount tx-sender))

        ;; Update total locked
        (var-set total-stx-locked (+ (var-get total-stx-locked) amount))

        ;; Create or update staking position
        (match (map-get? staking-positions tx-sender)
            existing-position
            (map-set staking-positions tx-sender
                {
                    amount: (+ (get amount existing-position) amount),
                    start-block: (get start-block existing-position),
                    lockup-blocks: (get lockup-blocks existing-position),
                    accumulated-yield: (get accumulated-yield existing-position)
                }
            )
            (map-set staking-positions tx-sender
                {
                    amount: amount,
                    start-block: stacks-block-height,
                    lockup-blocks: MIN-LOCKUP-BLOCKS,
                    accumulated-yield: u0
                }
            )
        )

        (ok amount)
    )
)

;; Withdraw STX by burning sySTX tokens
(define-public (withdraw-stx (amount uint))
    (let
        (
            (position (unwrap! (map-get? staking-positions tx-sender) ERR-NOT-STAKING))
            (unlock-height (+ (get start-block position) (get lockup-blocks position)))
        )
        (asserts! (not (var-get is-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (> amount u0) ERR-ZERO-AMOUNT)
        (asserts! (>= stacks-block-height unlock-height) ERR-LOCKUP-NOT-EXPIRED)
        (asserts! (>= (get amount position) amount) ERR-INSUFFICIENT-BALANCE)

        ;; Burn sySTX tokens
        (try! (ft-burn? sySTX amount tx-sender))

        ;; Transfer STX back to user
        (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))

        ;; Update position
        (if (is-eq (get amount position) amount)
            (map-delete staking-positions tx-sender)
            (map-set staking-positions tx-sender
                {
                    amount: (- (get amount position) amount),
                    start-block: (get start-block position),
                    lockup-blocks: (get lockup-blocks position),
                    accumulated-yield: (get accumulated-yield position)
                }
            )
        )

        ;; Update total locked
        (var-set total-stx-locked (- (var-get total-stx-locked) amount))

        (ok amount)
    )
)

;; Claim accumulated yield as YIELD tokens
(define-public (claim-yield)
    (let
        (
            (position (unwrap! (map-get? staking-positions tx-sender) ERR-NOT-STAKING))
            (blocks-staked (- stacks-block-height (get start-block position)))
            (cycles-completed (/ blocks-staked CYCLE-LENGTH))
            (yield-amount (/ (* (get amount position) (* cycles-completed YIELD-RATE-PER-CYCLE)) FEE-DENOMINATOR))
            (claimable-yield (- yield-amount (get accumulated-yield position)))
        )
        (asserts! (not (var-get is-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (> claimable-yield u0) ERR-ZERO-AMOUNT)

        ;; Mint YIELD tokens
        (try! (ft-mint? YIELD claimable-yield tx-sender))

        ;; Update position with claimed yield
        (map-set staking-positions tx-sender
            {
                amount: (get amount position),
                start-block: (get start-block position),
                lockup-blocks: (get lockup-blocks position),
                accumulated-yield: yield-amount
            }
        )

        ;; Update total yield distributed
        (var-set total-yield-distributed (+ (var-get total-yield-distributed) claimable-yield))

        (ok claimable-yield)
    )
)

;; Add liquidity to STX/sySTX pool
(define-public (add-liquidity-stx-systx (stx-amount uint) (systx-amount uint))
    (let
        (
            (current-stx (var-get stx-reserve))
            (current-systx (var-get systx-reserve))
            (liquidity-minted (if (is-eq current-stx u0)
                stx-amount
                (/ (* stx-amount (default-to u0 (map-get? pool-liquidity "STX-SYSTX"))) current-stx)
            ))
        )
        (asserts! (not (var-get is-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (> stx-amount u0) ERR-ZERO-AMOUNT)
        (asserts! (> systx-amount u0) ERR-ZERO-AMOUNT)

        ;; Transfer tokens to contract
        (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))
        (try! (ft-transfer? sySTX systx-amount tx-sender (as-contract tx-sender)))

        ;; Update reserves
        (var-set stx-reserve (+ current-stx stx-amount))
        (var-set systx-reserve (+ current-systx systx-amount))

        ;; Update LP position
        (map-set lp-positions
            { provider: tx-sender, pool: "STX-SYSTX" }
            { liquidity: (+ (get liquidity (default-to { liquidity: u0 } (map-get? lp-positions { provider: tx-sender, pool: "STX-SYSTX" }))) liquidity-minted) }
        )

        ;; Update total pool liquidity
        (map-set pool-liquidity "STX-SYSTX"
            (+ (default-to u0 (map-get? pool-liquidity "STX-SYSTX")) liquidity-minted)
        )

        (ok liquidity-minted)
    )
)

;; Remove liquidity from STX/sySTX pool
(define-public (remove-liquidity-stx-systx (liquidity-amount uint))
    (let
        (
            (lp-position (unwrap! (map-get? lp-positions { provider: tx-sender, pool: "STX-SYSTX" }) ERR-INSUFFICIENT-BALANCE))
            (total-liquidity (default-to u1 (map-get? pool-liquidity "STX-SYSTX")))
            (stx-amount (/ (* liquidity-amount (var-get stx-reserve)) total-liquidity))
            (systx-amount (/ (* liquidity-amount (var-get systx-reserve)) total-liquidity))
        )
        (asserts! (not (var-get is-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (>= (get liquidity lp-position) liquidity-amount) ERR-INSUFFICIENT-BALANCE)

        ;; Transfer tokens back to user
        (try! (as-contract (stx-transfer? stx-amount tx-sender tx-sender)))
        (try! (as-contract (ft-transfer? sySTX systx-amount tx-sender tx-sender)))

        ;; Update reserves
        (var-set stx-reserve (- (var-get stx-reserve) stx-amount))
        (var-set systx-reserve (- (var-get systx-reserve) systx-amount))

        ;; Update LP position
        (map-set lp-positions
            { provider: tx-sender, pool: "STX-SYSTX" }
            { liquidity: (- (get liquidity lp-position) liquidity-amount) }
        )

        ;; Update total pool liquidity
        (map-set pool-liquidity "STX-SYSTX" (- total-liquidity liquidity-amount))

        (ok { stx: stx-amount, systx: systx-amount })
    )
)

;; Swap STX for sySTX (instant liquidity)
(define-public (swap-stx-for-systx (stx-amount uint) (min-systx-out uint))
    (let
        (
            (stx-reserve-val (var-get stx-reserve))
            (systx-reserve-val (var-get systx-reserve))
            (fee (/ (* stx-amount PROTOCOL-FEE) FEE-DENOMINATOR))
            (stx-amount-after-fee (- stx-amount fee))
            (systx-out (/ (* stx-amount-after-fee systx-reserve-val) (+ stx-reserve-val stx-amount-after-fee)))
        )
        (asserts! (not (var-get is-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (> stx-amount u0) ERR-ZERO-AMOUNT)
        (asserts! (> systx-reserve-val u0) ERR-POOL-EMPTY)
        (asserts! (>= systx-out min-systx-out) ERR-SLIPPAGE-TOO-HIGH)

        ;; Transfer STX to contract
        (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

        ;; Transfer sySTX to user
        (try! (as-contract (ft-transfer? sySTX systx-out tx-sender tx-sender)))

        ;; Update reserves
        (var-set stx-reserve (+ stx-reserve-val stx-amount))
        (var-set systx-reserve (- systx-reserve-val systx-out))

        ;; Update treasury with fee
        (var-set protocol-treasury (+ (var-get protocol-treasury) fee))

        (ok systx-out)
    )
)

;; Swap sySTX for STX
(define-public (swap-systx-for-stx (systx-amount uint) (min-stx-out uint))
    (let
        (
            (stx-reserve-val (var-get stx-reserve))
            (systx-reserve-val (var-get systx-reserve))
            (fee (/ (* systx-amount PROTOCOL-FEE) FEE-DENOMINATOR))
            (systx-amount-after-fee (- systx-amount fee))
            (stx-out (/ (* systx-amount-after-fee stx-reserve-val) (+ systx-reserve-val systx-amount-after-fee)))
        )
        (asserts! (not (var-get is-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (> systx-amount u0) ERR-ZERO-AMOUNT)
        (asserts! (> stx-reserve-val u0) ERR-POOL-EMPTY)
        (asserts! (>= stx-out min-stx-out) ERR-SLIPPAGE-TOO-HIGH)

        ;; Transfer sySTX to contract
        (try! (ft-transfer? sySTX systx-amount tx-sender (as-contract tx-sender)))

        ;; Transfer STX to user
        (try! (as-contract (stx-transfer? stx-out tx-sender tx-sender)))

        ;; Update reserves
        (var-set systx-reserve (+ systx-reserve-val systx-amount))
        (var-set stx-reserve (- stx-reserve-val stx-out))

        (ok stx-out)
    )
)

;; Redeem YIELD tokens for STX
(define-public (redeem-yield (yield-amount uint))
    (let
        (
            ;; YIELD tokens redeemable at 1:1 for STX from treasury
            (stx-amount yield-amount)
        )
        (asserts! (not (var-get is-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (> yield-amount u0) ERR-ZERO-AMOUNT)
        (asserts! (>= (var-get protocol-treasury) stx-amount) ERR-INSUFFICIENT-BALANCE)

        ;; Burn YIELD tokens
        (try! (ft-burn? YIELD yield-amount tx-sender))

        ;; Transfer STX from treasury
        (try! (as-contract (stx-transfer? stx-amount tx-sender tx-sender)))

        ;; Update treasury
        (var-set protocol-treasury (- (var-get protocol-treasury) stx-amount))

        (ok stx-amount)
    )
)

;; Admin: Pause/unpause contract
(define-public (set-paused (paused bool))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (var-set is-paused paused)
        (ok paused)
    )
)

;; Admin: Fund treasury for yield redemptions
(define-public (fund-treasury (amount uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (> amount u0) ERR-ZERO-AMOUNT)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (var-set protocol-treasury (+ (var-get protocol-treasury) amount))
        (ok amount)
    )
)

;; read only functions

;; Get user's staking position
(define-read-only (get-staking-position (user principal))
    (map-get? staking-positions user)
)

;; Get user's pending yield
(define-read-only (get-pending-yield (user principal))
    (match (map-get? staking-positions user)
        position
        (let
            (
                (blocks-staked (- stacks-block-height (get start-block position)))
                (cycles-completed (/ blocks-staked CYCLE-LENGTH))
                (yield-amount (/ (* (get amount position) (* cycles-completed YIELD-RATE-PER-CYCLE)) FEE-DENOMINATOR))
            )
            (ok (- yield-amount (get accumulated-yield position)))
        )
        (err u0)
    )
)

;; Get STX/sySTX pool reserves
(define-read-only (get-stx-systx-reserves)
    {
        stx: (var-get stx-reserve),
        systx: (var-get systx-reserve)
    }
)

;; Get expected output for STX to sySTX swap
(define-read-only (get-stx-to-systx-quote (stx-amount uint))
    (let
        (
            (stx-reserve-val (var-get stx-reserve))
            (systx-reserve-val (var-get systx-reserve))
            (fee (/ (* stx-amount PROTOCOL-FEE) FEE-DENOMINATOR))
            (stx-amount-after-fee (- stx-amount fee))
        )
        (if (is-eq stx-reserve-val u0)
            u0
            (/ (* stx-amount-after-fee systx-reserve-val) (+ stx-reserve-val stx-amount-after-fee))
        )
    )
)

;; Get expected output for sySTX to STX swap
(define-read-only (get-systx-to-stx-quote (systx-amount uint))
    (let
        (
            (stx-reserve-val (var-get stx-reserve))
            (systx-reserve-val (var-get systx-reserve))
            (fee (/ (* systx-amount PROTOCOL-FEE) FEE-DENOMINATOR))
            (systx-amount-after-fee (- systx-amount fee))
        )
        (if (is-eq systx-reserve-val u0)
            u0
            (/ (* systx-amount-after-fee stx-reserve-val) (+ systx-reserve-val systx-amount-after-fee))
        )
    )
)

;; Get total STX locked in protocol
(define-read-only (get-total-stx-locked)
    (var-get total-stx-locked)
)

;; Get total yield distributed
(define-read-only (get-total-yield-distributed)
    (var-get total-yield-distributed)
)

;; Get protocol treasury balance
(define-read-only (get-treasury-balance)
    (var-get protocol-treasury)
)

;; Get LP position for a user in a pool
(define-read-only (get-lp-position (user principal) (pool (string-ascii 10)))
    (map-get? lp-positions { provider: user, pool: pool })
)

;; Get total liquidity in a pool
(define-read-only (get-pool-liquidity (pool (string-ascii 10)))
    (default-to u0 (map-get? pool-liquidity pool))
)

;; Check if contract is paused
(define-read-only (is-contract-paused)
    (var-get is-paused)
)

;; Get sySTX balance
(define-read-only (get-systx-balance (account principal))
    (ft-get-balance sySTX account)
)

;; Get YIELD balance
(define-read-only (get-yield-balance (account principal))
    (ft-get-balance YIELD account)
)

;; private functions
;;
