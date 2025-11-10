;; lease-abstraction-manager
;; Extract lease terms, track critical dates, manage renewal options,
;; coordinate amendments, and maintain lease database

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-data (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-expired (err u105))
(define-constant err-invalid-status (err u106))

;; Lease status constants
(define-constant status-draft u0)
(define-constant status-active u1)
(define-constant status-expired u2)
(define-constant status-terminated u3)
(define-constant status-renewed u4)

;; Option status constants
(define-constant option-available u0)
(define-constant option-exercised u1)
(define-constant option-expired u2)
(define-constant option-declined u3)

;; Data Variables
(define-data-var lease-counter uint u0)
(define-data-var amendment-counter uint u0)
(define-data-var option-counter uint u0)

;; Data Maps
(define-map leases
    uint
    {
        property-address: (string-ascii 200),
        tenant-name: (string-ascii 100),
        landlord: principal,
        tenant: principal,
        commencement-date: uint,
        expiration-date: uint,
        base-rent: uint,
        rent-currency: (string-ascii 10),
        square-footage: uint,
        security-deposit: uint,
        status: uint,
        created-by: principal,
        creation-date: uint,
        last-modified: uint
    }
)

(define-map lease-terms
    uint
    {
        lease-id: uint,
        rent-escalation-rate: uint,
        escalation-frequency: uint,
        payment-day: uint,
        late-fee-percentage: uint,
        maintenance-responsibility: (string-ascii 50),
        use-restriction: (string-ascii 200),
        sublease-allowed: bool,
        insurance-required: bool
    }
)

(define-map renewal-options
    uint
    {
        lease-id: uint,
        option-period-months: uint,
        renewal-rent: uint,
        notice-required-days: uint,
        exercise-deadline: uint,
        status: uint,
        exercised-by: (optional principal),
        exercise-date: (optional uint)
    }
)

(define-map amendments
    uint
    {
        lease-id: uint,
        amendment-date: uint,
        description: (string-ascii 500),
        modified-fields: (string-ascii 200),
        previous-value: (string-ascii 200),
        new-value: (string-ascii 200),
        authorized-by: principal,
        effective-date: uint
    }
)

(define-map critical-dates
    { lease-id: uint, date-type: (string-ascii 50) }
    {
        date-value: uint,
        description: (string-ascii 200),
        notification-sent: bool,
        completed: bool
    }
)

(define-map property-managers
    principal
    {
        name: (string-ascii 100),
        company: (string-ascii 100),
        authorized: bool
    }
)

(define-map lease-participants
    { lease-id: uint, participant: principal }
    { role: (string-ascii 50), authorized: bool }
)

;; Authorization Functions
(define-private (is-contract-owner)
    (is-eq tx-sender contract-owner)
)

(define-private (is-authorized-manager)
    (match (map-get? property-managers tx-sender)
        manager (get authorized manager)
        false
    )
)

(define-private (is-lease-participant (lease-id uint))
    (match (map-get? lease-participants { lease-id: lease-id, participant: tx-sender })
        participant (get authorized participant)
        false
    )
)

;; Public Functions

;; Register property manager
(define-public (register-manager (manager-address principal)
                                (name (string-ascii 100))
                                (company (string-ascii 100)))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (map-set property-managers manager-address
            {
                name: name,
                company: company,
                authorized: true
            }
        )
        (ok true)
    )
)

;; Revoke manager authorization
(define-public (revoke-manager (manager-address principal))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (match (map-get? property-managers manager-address)
            manager (map-set property-managers manager-address
                (merge manager { authorized: false })
            )
            false
        )
        (ok true)
    )
)

;; Create new lease abstraction
(define-public (create-lease (property-address (string-ascii 200))
                            (tenant-name (string-ascii 100))
                            (landlord principal)
                            (tenant principal)
                            (commencement-date uint)
                            (expiration-date uint)
                            (base-rent uint)
                            (rent-currency (string-ascii 10))
                            (square-footage uint)
                            (security-deposit uint))
    (let
        (
            (lease-id (+ (var-get lease-counter) u1))
        )
        (asserts! (is-authorized-manager) err-unauthorized)
        (asserts! (> (len property-address) u0) err-invalid-data)
        (asserts! (< commencement-date expiration-date) err-invalid-data)
        (asserts! (> base-rent u0) err-invalid-data)
        (map-set leases lease-id
            {
                property-address: property-address,
                tenant-name: tenant-name,
                landlord: landlord,
                tenant: tenant,
                commencement-date: commencement-date,
                expiration-date: expiration-date,
                base-rent: base-rent,
                rent-currency: rent-currency,
                square-footage: square-footage,
                security-deposit: security-deposit,
                status: status-active,
                created-by: tx-sender,
                creation-date: stacks-block-height,
                last-modified: stacks-block-height
            }
        )
        (map-set lease-participants { lease-id: lease-id, participant: landlord }
            { role: "landlord", authorized: true }
        )
        (map-set lease-participants { lease-id: lease-id, participant: tenant }
            { role: "tenant", authorized: true }
        )
        (var-set lease-counter lease-id)
        (ok lease-id)
    )
)

;; Add lease terms
(define-public (add-lease-terms (lease-id uint)
                               (rent-escalation-rate uint)
                               (escalation-frequency uint)
                               (payment-day uint)
                               (late-fee-percentage uint)
                               (maintenance-responsibility (string-ascii 50))
                               (use-restriction (string-ascii 200))
                               (sublease-allowed bool)
                               (insurance-required bool))
    (let
        (
            (lease (unwrap! (map-get? leases lease-id) err-not-found))
        )
        (asserts! (or (is-authorized-manager) (is-lease-participant lease-id)) err-unauthorized)
        (map-set lease-terms lease-id
            {
                lease-id: lease-id,
                rent-escalation-rate: rent-escalation-rate,
                escalation-frequency: escalation-frequency,
                payment-day: payment-day,
                late-fee-percentage: late-fee-percentage,
                maintenance-responsibility: maintenance-responsibility,
                use-restriction: use-restriction,
                sublease-allowed: sublease-allowed,
                insurance-required: insurance-required
            }
        )
        (ok true)
    )
)

;; Add renewal option
(define-public (add-renewal-option (lease-id uint)
                                  (option-period-months uint)
                                  (renewal-rent uint)
                                  (notice-required-days uint)
                                  (exercise-deadline uint))
    (let
        (
            (option-id (+ (var-get option-counter) u1))
            (lease (unwrap! (map-get? leases lease-id) err-not-found))
        )
        (asserts! (or (is-authorized-manager) (is-lease-participant lease-id)) err-unauthorized)
        (map-set renewal-options option-id
            {
                lease-id: lease-id,
                option-period-months: option-period-months,
                renewal-rent: renewal-rent,
                notice-required-days: notice-required-days,
                exercise-deadline: exercise-deadline,
                status: option-available,
                exercised-by: none,
                exercise-date: none
            }
        )
        (var-set option-counter option-id)
        (ok option-id)
    )
)

;; Exercise renewal option
(define-public (exercise-renewal-option (option-id uint))
    (let
        (
            (option (unwrap! (map-get? renewal-options option-id) err-not-found))
            (lease (unwrap! (map-get? leases (get lease-id option)) err-not-found))
        )
        (asserts! (is-lease-participant (get lease-id option)) err-unauthorized)
        (asserts! (is-eq (get status option) option-available) err-invalid-status)
        (asserts! (<= stacks-block-height (get exercise-deadline option)) err-expired)
        (map-set renewal-options option-id
            (merge option {
                status: option-exercised,
                exercised-by: (some tx-sender),
                exercise-date: (some stacks-block-height)
            })
        )
        (ok true)
    )
)

;; Add amendment
(define-public (add-amendment (lease-id uint)
                             (description (string-ascii 500))
                             (modified-fields (string-ascii 200))
                             (previous-value (string-ascii 200))
                             (new-value (string-ascii 200))
                             (effective-date uint))
    (let
        (
            (amendment-id (+ (var-get amendment-counter) u1))
            (lease (unwrap! (map-get? leases lease-id) err-not-found))
        )
        (asserts! (or (is-authorized-manager) (is-lease-participant lease-id)) err-unauthorized)
        (map-set amendments amendment-id
            {
                lease-id: lease-id,
                amendment-date: stacks-block-height,
                description: description,
                modified-fields: modified-fields,
                previous-value: previous-value,
                new-value: new-value,
                authorized-by: tx-sender,
                effective-date: effective-date
            }
        )
        (map-set leases lease-id
            (merge lease { last-modified: stacks-block-height })
        )
        (var-set amendment-counter amendment-id)
        (ok amendment-id)
    )
)

;; Add critical date
(define-public (add-critical-date (lease-id uint)
                                 (date-type (string-ascii 50))
                                 (date-value uint)
                                 (description (string-ascii 200)))
    (let
        (
            (lease (unwrap! (map-get? leases lease-id) err-not-found))
        )
        (asserts! (or (is-authorized-manager) (is-lease-participant lease-id)) err-unauthorized)
        (map-set critical-dates { lease-id: lease-id, date-type: date-type }
            {
                date-value: date-value,
                description: description,
                notification-sent: false,
                completed: false
            }
        )
        (ok true)
    )
)

;; Mark critical date notification sent
(define-public (mark-notification-sent (lease-id uint) (date-type (string-ascii 50)))
    (let
        (
            (critical-date (unwrap! (map-get? critical-dates { lease-id: lease-id, date-type: date-type }) err-not-found))
        )
        (asserts! (is-authorized-manager) err-unauthorized)
        (map-set critical-dates { lease-id: lease-id, date-type: date-type }
            (merge critical-date { notification-sent: true })
        )
        (ok true)
    )
)

;; Update lease status
(define-public (update-lease-status (lease-id uint) (new-status uint))
    (let
        (
            (lease (unwrap! (map-get? leases lease-id) err-not-found))
        )
        (asserts! (is-authorized-manager) err-unauthorized)
        (asserts! (<= new-status status-renewed) err-invalid-data)
        (map-set leases lease-id
            (merge lease {
                status: new-status,
                last-modified: stacks-block-height
            })
        )
        (ok true)
    )
)

;; Read-only Functions

(define-read-only (get-lease (lease-id uint))
    (ok (map-get? leases lease-id))
)

(define-read-only (get-lease-terms (lease-id uint))
    (ok (map-get? lease-terms lease-id))
)

(define-read-only (get-renewal-option (option-id uint))
    (ok (map-get? renewal-options option-id))
)

(define-read-only (get-amendment (amendment-id uint))
    (ok (map-get? amendments amendment-id))
)

(define-read-only (get-critical-date (lease-id uint) (date-type (string-ascii 50)))
    (ok (map-get? critical-dates { lease-id: lease-id, date-type: date-type }))
)

(define-read-only (get-manager-info (manager-address principal))
    (ok (map-get? property-managers manager-address))
)

(define-read-only (get-lease-participant (lease-id uint) (participant principal))
    (ok (map-get? lease-participants { lease-id: lease-id, participant: participant }))
)

(define-read-only (get-lease-counter)
    (ok (var-get lease-counter))
)

(define-read-only (get-amendment-counter)
    (ok (var-get amendment-counter))
)

(define-read-only (get-option-counter)
    (ok (var-get option-counter))
)

(define-read-only (get-contract-owner)
    (ok contract-owner)
)

(define-read-only (is-lease-active (lease-id uint))
    (match (map-get? leases lease-id)
        lease
        (ok {
            is-active: (is-eq (get status lease) status-active),
            status: (get status lease),
            expiration-date: (get expiration-date lease)
        })
        (ok {
            is-active: false,
            status: u0,
            expiration-date: u0
        })
    )
)
