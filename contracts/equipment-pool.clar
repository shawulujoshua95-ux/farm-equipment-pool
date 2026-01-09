;; Farm Equipment Shared Ownership Pool
;; A smart contract for farmers to collectively own and share expensive farm equipment

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-tokens (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-invalid-amount (err u105))
(define-constant err-not-owner (err u106))
(define-constant err-time-conflict (err u107))
(define-constant err-invalid-time (err u108))
(define-constant err-equipment-inactive (err u109))
(define-constant err-no-reservation (err u110))
(define-constant err-past-date (err u111))
(define-constant err-exceeds-ownership (err u112))
(define-constant err-no-tokens-available (err u113))

;; Equipment status types
(define-constant status-active u1)
(define-constant status-maintenance u2)
(define-constant status-retired u3)

;; Data Variables
(define-data-var next-equipment-id uint u1)
(define-data-var next-reservation-id uint u1)
(define-data-var next-maintenance-id uint u1)

;; Data Maps

;; Equipment pool information
(define-map equipment-pools
  { equipment-id: uint }
  {
    name: (string-ascii 100),
    purchase-price: uint,
    total-tokens: uint,
    available-tokens: uint,
    status: uint,
    creation-date: uint,
    total-hours-used: uint,
    maintenance-fee-per-token: uint,
    pool-balance: uint
  }
)

;; Token ownership tracking
(define-map token-ownership
  { equipment-id: uint, owner: principal }
  { token-count: uint }
)

;; Time slot reservations (date format: YYYYMMDD)
(define-map reservations
  { reservation-id: uint }
  {
    equipment-id: uint,
    farmer: principal,
    date: uint,
    start-hour: uint,
    end-hour: uint,
    is-active: bool
  }
)

;; Booking calendar to check conflicts
(define-map booking-calendar
  { equipment-id: uint, date: uint, hour: uint }
  { reserved-by: principal }
)

;; Maintenance records
(define-map maintenance-records
  { maintenance-id: uint }
  {
    equipment-id: uint,
    date: uint,
    cost: uint,
    description: (string-ascii 200),
    hours-at-maintenance: uint
  }
)

;; Farmer reservation index
(define-map farmer-reservations
  { farmer: principal, equipment-id: uint, index: uint }
  { reservation-id: uint }
)

(define-map farmer-reservation-count
  { farmer: principal, equipment-id: uint }
  { count: uint }
)

;; Maintenance contributions tracking
(define-map maintenance-contributions
  { equipment-id: uint, farmer: principal, period: uint }
  { amount: uint, paid: bool }
)

;; Public Functions

;; Create a new equipment pool
(define-public (create-equipment-pool (name (string-ascii 100)) (purchase-price uint) (total-tokens uint))
  (let
    (
      (equipment-id (var-get next-equipment-id))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> total-tokens u0) err-invalid-amount)
    (asserts! (> purchase-price u0) err-invalid-amount)
    
    (map-set equipment-pools
      { equipment-id: equipment-id }
      {
        name: name,
        purchase-price: purchase-price,
        total-tokens: total-tokens,
        available-tokens: total-tokens,
        status: status-active,
        creation-date: burn-block-height,
        total-hours-used: u0,
        maintenance-fee-per-token: u1000,
        pool-balance: u0
      }
    )
    
    (var-set next-equipment-id (+ equipment-id u1))
    (ok equipment-id)
  )
)

;; Purchase ownership tokens
(define-public (purchase-tokens (equipment-id uint) (token-amount uint))
  (let
    (
      (equipment (unwrap! (map-get? equipment-pools { equipment-id: equipment-id }) err-not-found))
      (current-ownership (default-to { token-count: u0 } 
        (map-get? token-ownership { equipment-id: equipment-id, owner: tx-sender })))
      (token-price (/ (get purchase-price equipment) (get total-tokens equipment)))
      (total-cost (* token-amount token-price))
    )
    (asserts! (>= (get available-tokens equipment) token-amount) err-no-tokens-available)
    (asserts! (> token-amount u0) err-invalid-amount)
    (asserts! (is-eq (get status equipment) status-active) err-equipment-inactive)
    
    ;; Transfer payment (in production would use stx-transfer?)
    (asserts! (>= (stx-get-balance tx-sender) total-cost) err-insufficient-funds)
    
    ;; Update equipment pool
    (map-set equipment-pools
      { equipment-id: equipment-id }
      (merge equipment { 
        available-tokens: (- (get available-tokens equipment) token-amount),
        pool-balance: (+ (get pool-balance equipment) total-cost)
      })
    )
    
    ;; Update owner's token balance
    (map-set token-ownership
      { equipment-id: equipment-id, owner: tx-sender }
      { token-count: (+ (get token-count current-ownership) token-amount) }
    )
    
    (ok true)
  )
)

;; Transfer tokens to another farmer
(define-public (transfer-tokens (equipment-id uint) (recipient principal) (token-amount uint))
  (let
    (
      (sender-ownership (unwrap! (map-get? token-ownership { equipment-id: equipment-id, owner: tx-sender }) 
        err-insufficient-tokens))
      (recipient-ownership (default-to { token-count: u0 } 
        (map-get? token-ownership { equipment-id: equipment-id, owner: recipient })))
    )
    (asserts! (>= (get token-count sender-ownership) token-amount) err-insufficient-tokens)
    (asserts! (> token-amount u0) err-invalid-amount)
    
    ;; Deduct from sender
    (map-set token-ownership
      { equipment-id: equipment-id, owner: tx-sender }
      { token-count: (- (get token-count sender-ownership) token-amount) }
    )
    
    ;; Add to recipient
    (map-set token-ownership
      { equipment-id: equipment-id, owner: recipient }
      { token-count: (+ (get token-count recipient-ownership) token-amount) }
    )
    
    (ok true)
  )
)

;; Sell tokens back to the pool
(define-public (sell-tokens-back (equipment-id uint) (token-amount uint))
  (let
    (
      (equipment (unwrap! (map-get? equipment-pools { equipment-id: equipment-id }) err-not-found))
      (ownership (unwrap! (map-get? token-ownership { equipment-id: equipment-id, owner: tx-sender }) 
        err-insufficient-tokens))
      (token-price (/ (get purchase-price equipment) (get total-tokens equipment)))
      (refund-amount (* token-amount token-price))
    )
    (asserts! (>= (get token-count ownership) token-amount) err-insufficient-tokens)
    (asserts! (> token-amount u0) err-invalid-amount)
    (asserts! (>= (get pool-balance equipment) refund-amount) err-insufficient-funds)
    
    ;; Update equipment pool
    (map-set equipment-pools
      { equipment-id: equipment-id }
      (merge equipment { 
        available-tokens: (+ (get available-tokens equipment) token-amount),
        pool-balance: (- (get pool-balance equipment) refund-amount)
      })
    )
    
    ;; Update owner's token balance
    (map-set token-ownership
      { equipment-id: equipment-id, owner: tx-sender }
      { token-count: (- (get token-count ownership) token-amount) }
    )
    
    (ok refund-amount)
  )
)

;; Reserve a time slot for equipment usage (4-hour max for simplicity)
(define-public (reserve-time-slot (equipment-id uint) (date uint) (start-hour uint) (end-hour uint))
  (let
    (
      (equipment (unwrap! (map-get? equipment-pools { equipment-id: equipment-id }) err-not-found))
      (ownership (unwrap! (map-get? token-ownership { equipment-id: equipment-id, owner: tx-sender }) 
        err-insufficient-tokens))
      (reservation-id (var-get next-reservation-id))
      (hours-requested (- end-hour start-hour))
    )
    (asserts! (is-eq (get status equipment) status-active) err-equipment-inactive)
    (asserts! (> (get token-count ownership) u0) err-insufficient-tokens)
    (asserts! (< start-hour u24) err-invalid-time)
    (asserts! (<= end-hour u24) err-invalid-time)
    (asserts! (< start-hour end-hour) err-invalid-time)
    (asserts! (>= date u20240101) err-past-date)
    
    ;; Manual conflict checking for each hour
    (asserts! (is-none (map-get? booking-calendar { equipment-id: equipment-id, date: date, hour: start-hour })) err-time-conflict)
    (asserts! (or (>= (+ start-hour u1) end-hour) 
      (is-none (map-get? booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u1) }))) err-time-conflict)
    (asserts! (or (>= (+ start-hour u2) end-hour) 
      (is-none (map-get? booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u2) }))) err-time-conflict)
    (asserts! (or (>= (+ start-hour u3) end-hour) 
      (is-none (map-get? booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u3) }))) err-time-conflict)
    (asserts! (or (>= (+ start-hour u4) end-hour) 
      (is-none (map-get? booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u4) }))) err-time-conflict)
    (asserts! (or (>= (+ start-hour u5) end-hour) 
      (is-none (map-get? booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u5) }))) err-time-conflict)
    (asserts! (or (>= (+ start-hour u6) end-hour) 
      (is-none (map-get? booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u6) }))) err-time-conflict)
    (asserts! (or (>= (+ start-hour u7) end-hour) 
      (is-none (map-get? booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u7) }))) err-time-conflict)
    
    ;; Create reservation
    (map-set reservations
      { reservation-id: reservation-id }
      {
        equipment-id: equipment-id,
        farmer: tx-sender,
        date: date,
        start-hour: start-hour,
        end-hour: end-hour,
        is-active: true
      }
    )
    
    ;; Book hours manually
    (map-set booking-calendar { equipment-id: equipment-id, date: date, hour: start-hour } { reserved-by: tx-sender })
    (if (< (+ start-hour u1) end-hour) 
      (map-set booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u1) } { reserved-by: tx-sender }) true)
    (if (< (+ start-hour u2) end-hour) 
      (map-set booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u2) } { reserved-by: tx-sender }) true)
    (if (< (+ start-hour u3) end-hour) 
      (map-set booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u3) } { reserved-by: tx-sender }) true)
    (if (< (+ start-hour u4) end-hour) 
      (map-set booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u4) } { reserved-by: tx-sender }) true)
    (if (< (+ start-hour u5) end-hour) 
      (map-set booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u5) } { reserved-by: tx-sender }) true)
    (if (< (+ start-hour u6) end-hour) 
      (map-set booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u6) } { reserved-by: tx-sender }) true)
    (if (< (+ start-hour u7) end-hour) 
      (map-set booking-calendar { equipment-id: equipment-id, date: date, hour: (+ start-hour u7) } { reserved-by: tx-sender }) true)
    
    ;; Update farmer's reservation index
    (let
      (
        (current-count (default-to { count: u0 } 
          (map-get? farmer-reservation-count { farmer: tx-sender, equipment-id: equipment-id })))
      )
      (map-set farmer-reservations
        { farmer: tx-sender, equipment-id: equipment-id, index: (get count current-count) }
        { reservation-id: reservation-id }
      )
      (map-set farmer-reservation-count
        { farmer: tx-sender, equipment-id: equipment-id }
        { count: (+ (get count current-count) u1) }
      )
    )
    
    (var-set next-reservation-id (+ reservation-id u1))
    (ok reservation-id)
  )
)

;; Cancel a reservation
(define-public (cancel-reservation (reservation-id uint))
  (let
    (
      (reservation (unwrap! (map-get? reservations { reservation-id: reservation-id }) err-no-reservation))
      (equip-id (get equipment-id reservation))
      (res-date (get date reservation))
      (s-hour (get start-hour reservation))
      (e-hour (get end-hour reservation))
    )
    (asserts! (is-eq (get farmer reservation) tx-sender) err-not-owner)
    (asserts! (get is-active reservation) err-no-reservation)
    
    ;; Mark reservation as cancelled
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation { is-active: false })
    )
    
    ;; Clear calendar slots manually
    (map-delete booking-calendar { equipment-id: equip-id, date: res-date, hour: s-hour })
    (if (< (+ s-hour u1) e-hour) 
      (map-delete booking-calendar { equipment-id: equip-id, date: res-date, hour: (+ s-hour u1) }) true)
    (if (< (+ s-hour u2) e-hour) 
      (map-delete booking-calendar { equipment-id: equip-id, date: res-date, hour: (+ s-hour u2) }) true)
    (if (< (+ s-hour u3) e-hour) 
      (map-delete booking-calendar { equipment-id: equip-id, date: res-date, hour: (+ s-hour u3) }) true)
    (if (< (+ s-hour u4) e-hour) 
      (map-delete booking-calendar { equipment-id: equip-id, date: res-date, hour: (+ s-hour u4) }) true)
    (if (< (+ s-hour u5) e-hour) 
      (map-delete booking-calendar { equipment-id: equip-id, date: res-date, hour: (+ s-hour u5) }) true)
    (if (< (+ s-hour u6) e-hour) 
      (map-delete booking-calendar { equipment-id: equip-id, date: res-date, hour: (+ s-hour u6) }) true)
    (if (< (+ s-hour u7) e-hour) 
      (map-delete booking-calendar { equipment-id: equip-id, date: res-date, hour: (+ s-hour u7) }) true)
    
    (ok true)
  )
)

;; Record equipment maintenance
(define-public (record-maintenance (equipment-id uint) (cost uint) (description (string-ascii 200)))
  (let
    (
      (equipment (unwrap! (map-get? equipment-pools { equipment-id: equipment-id }) err-not-found))
      (maintenance-id (var-get next-maintenance-id))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set maintenance-records
      { maintenance-id: maintenance-id }
      {
        equipment-id: equipment-id,
        date: burn-block-height,
        cost: cost,
        description: description,
        hours-at-maintenance: (get total-hours-used equipment)
      }
    )
    
    (var-set next-maintenance-id (+ maintenance-id u1))
    (ok maintenance-id)
  )
)

;; Update equipment status
(define-public (update-equipment-status (equipment-id uint) (new-status uint))
  (let
    (
      (equipment (unwrap! (map-get? equipment-pools { equipment-id: equipment-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (or (is-eq new-status status-active) 
                  (or (is-eq new-status status-maintenance) 
                      (is-eq new-status status-retired))) err-invalid-amount)
    
    (map-set equipment-pools
      { equipment-id: equipment-id }
      (merge equipment { status: new-status })
    )
    
    (ok true)
  )
)

;; Contribute maintenance fees
(define-public (contribute-maintenance (equipment-id uint) (period uint))
  (let
    (
      (equipment (unwrap! (map-get? equipment-pools { equipment-id: equipment-id }) err-not-found))
      (ownership (unwrap! (map-get? token-ownership { equipment-id: equipment-id, owner: tx-sender }) 
        err-insufficient-tokens))
      (contribution-amount (* (get token-count ownership) (get maintenance-fee-per-token equipment)))
    )
    (asserts! (> (get token-count ownership) u0) err-insufficient-tokens)
    
    (map-set maintenance-contributions
      { equipment-id: equipment-id, farmer: tx-sender, period: period }
      { amount: contribution-amount, paid: true }
    )
    
    (map-set equipment-pools
      { equipment-id: equipment-id }
      (merge equipment { pool-balance: (+ (get pool-balance equipment) contribution-amount) })
    )
    
    (ok contribution-amount)
  )
)

;; Distribute rental income to token holders
(define-public (distribute-rental-income (equipment-id uint) (total-income uint) (recipient principal))
  (let
    (
      (equipment (unwrap! (map-get? equipment-pools { equipment-id: equipment-id }) err-not-found))
      (ownership (unwrap! (map-get? token-ownership { equipment-id: equipment-id, owner: recipient }) 
        err-insufficient-tokens))
      (ownership-percentage (/ (* (get token-count ownership) u100) (get total-tokens equipment)))
      (recipient-share (/ (* total-income ownership-percentage) u100))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (>= (get pool-balance equipment) recipient-share) err-insufficient-funds)
    
    (map-set equipment-pools
      { equipment-id: equipment-id }
      (merge equipment { pool-balance: (- (get pool-balance equipment) recipient-share) })
    )
    
    (ok recipient-share)
  )
)

;; Set maintenance fee per token
(define-public (set-maintenance-fee (equipment-id uint) (new-fee uint))
  (let
    (
      (equipment (unwrap! (map-get? equipment-pools { equipment-id: equipment-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set equipment-pools
      { equipment-id: equipment-id }
      (merge equipment { maintenance-fee-per-token: new-fee })
    )
    
    (ok true)
  )
)

;; Update total hours used
(define-public (update-usage-hours (equipment-id uint) (hours uint))
  (let
    (
      (equipment (unwrap! (map-get? equipment-pools { equipment-id: equipment-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set equipment-pools
      { equipment-id: equipment-id }
      (merge equipment { total-hours-used: (+ (get total-hours-used equipment) hours) })
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get equipment pool details
(define-read-only (get-equipment-pool (equipment-id uint))
  (map-get? equipment-pools { equipment-id: equipment-id })
)

;; Get token ownership for a farmer
(define-read-only (get-token-ownership (equipment-id uint) (owner principal))
  (map-get? token-ownership { equipment-id: equipment-id, owner: owner })
)

;; Calculate ownership percentage
(define-read-only (get-ownership-percentage (equipment-id uint) (owner principal))
  (let
    (
      (equipment (unwrap! (map-get? equipment-pools { equipment-id: equipment-id }) err-not-found))
      (ownership (unwrap! (map-get? token-ownership { equipment-id: equipment-id, owner: owner }) 
        err-insufficient-tokens))
    )
    (ok (/ (* (get token-count ownership) u100) (get total-tokens equipment)))
  )
)

;; Get reservation details
(define-read-only (get-reservation (reservation-id uint))
  (map-get? reservations { reservation-id: reservation-id })
)

;; Check if time slot is available
(define-read-only (check-availability (equipment-id uint) (date uint) (hour uint))
  (map-get? booking-calendar { equipment-id: equipment-id, date: date, hour: hour })
)

;; Get maintenance record
(define-read-only (get-maintenance-record (maintenance-id uint))
  (map-get? maintenance-records { maintenance-id: maintenance-id })
)

;; Get pool balance
(define-read-only (get-pool-balance (equipment-id uint))
  (match (map-get? equipment-pools { equipment-id: equipment-id })
    equipment (ok (get pool-balance equipment))
    err-not-found
  )
)

;; Get farmer's reservation count
(define-read-only (get-farmer-reservation-count (farmer principal) (equipment-id uint))
  (default-to { count: u0 } 
    (map-get? farmer-reservation-count { farmer: farmer, equipment-id: equipment-id }))
)

;; Get specific farmer reservation by index
(define-read-only (get-farmer-reservation-by-index (farmer principal) (equipment-id uint) (index uint))
  (map-get? farmer-reservations { farmer: farmer, equipment-id: equipment-id, index: index })
)

;; Get maintenance contribution status
(define-read-only (get-maintenance-contribution (equipment-id uint) (farmer principal) (period uint))
  (map-get? maintenance-contributions { equipment-id: equipment-id, farmer: farmer, period: period })
)

;; Private functions (none needed with inline implementation)

;; title: equipment-pool
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

