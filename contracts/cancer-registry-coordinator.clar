;; Cancer Registry Coordinator Contract
;; Records cancer diagnoses, tracks treatments, monitors outcomes, and aggregates research data

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-stage (err u103))
(define-constant err-already-exists (err u104))

;; Data Variables
(define-data-var diagnosis-nonce uint u0)
(define-data-var treatment-nonce uint u0)
(define-data-var outcome-nonce uint u0)

;; Data Maps

;; Healthcare Providers
(define-map providers
    { provider: principal }
    {
        name: (string-ascii 200),
        specialty: (string-ascii 100),
        authorized: bool,
        registered-at: uint
    }
)

;; Cancer Diagnoses
(define-map diagnoses
    { diagnosis-id: uint }
    {
        patient-id: (string-ascii 50),
        icd-code: (string-ascii 10),
        stage: uint,
        histology: (string-ascii 100),
        diagnosed-at: uint,
        provider: principal,
        status: (string-ascii 20)
    }
)

;; Treatment Records
(define-map treatments
    { treatment-id: uint }
    {
        diagnosis-id: uint,
        treatment-type: (string-ascii 100),
        protocol: (string-ascii 200),
        started-at: uint,
        completed-at: uint,
        provider: principal,
        status: (string-ascii 20)
    }
)

;; Patient Outcomes
(define-map outcomes
    { outcome-id: uint }
    {
        diagnosis-id: uint,
        outcome-type: (string-ascii 50),
        survival-months: uint,
        quality-score: uint,
        recorded-at: uint,
        notes: (string-ascii 300)
    }
)

;; Registry Statistics
(define-map registry-stats
    { stat-type: (string-ascii 50) }
    {
        count: uint,
        last-updated: uint
    }
)

;; Admin Functions

(define-public (authorize-provider (provider principal) (name (string-ascii 200)) (specialty (string-ascii 100)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set providers
            { provider: provider }
            {
                name: name,
                specialty: specialty,
                authorized: true,
                registered-at: block-height
            }
        ))
    )
)

;; Read-Only Functions

(define-read-only (get-provider (provider principal))
    (map-get? providers { provider: provider })
)

(define-read-only (get-diagnosis (diagnosis-id uint))
    (map-get? diagnoses { diagnosis-id: diagnosis-id })
)

(define-read-only (get-treatment (treatment-id uint))
    (map-get? treatments { treatment-id: treatment-id })
)

(define-read-only (get-outcome (outcome-id uint))
    (map-get? outcomes { outcome-id: outcome-id })
)

(define-read-only (get-registry-stat (stat-type (string-ascii 50)))
    (map-get? registry-stats { stat-type: stat-type })
)

(define-read-only (is-authorized-provider (provider principal))
    (match (map-get? providers { provider: provider })
        prov-data (get authorized prov-data)
        false
    )
)

;; Public Functions

;; Record Cancer Diagnosis
(define-public (record-diagnosis (patient-id (string-ascii 50)) (icd-code (string-ascii 10)) 
                                 (stage uint) (histology (string-ascii 100)))
    (let
        (
            (diagnosis-id (+ (var-get diagnosis-nonce) u1))
            (provider-data (unwrap! (map-get? providers { provider: tx-sender }) err-not-found))
        )
        (asserts! (get authorized provider-data) err-unauthorized)
        (asserts! (<= stage u4) err-invalid-stage)
        (map-set diagnoses
            { diagnosis-id: diagnosis-id }
            {
                patient-id: patient-id,
                icd-code: icd-code,
                stage: stage,
                histology: histology,
                diagnosed-at: block-height,
                provider: tx-sender,
                status: "active"
            }
        )
        (var-set diagnosis-nonce diagnosis-id)
        (update-stats "total-diagnoses")
        (ok diagnosis-id)
    )
)

;; Track Treatment Protocol
(define-public (track-treatment (diagnosis-id uint) (treatment-type (string-ascii 100)) (protocol (string-ascii 200)))
    (let
        (
            (treatment-id (+ (var-get treatment-nonce) u1))
            (diagnosis (unwrap! (map-get? diagnoses { diagnosis-id: diagnosis-id }) err-not-found))
            (provider-data (unwrap! (map-get? providers { provider: tx-sender }) err-not-found))
        )
        (asserts! (get authorized provider-data) err-unauthorized)
        (map-set treatments
            { treatment-id: treatment-id }
            {
                diagnosis-id: diagnosis-id,
                treatment-type: treatment-type,
                protocol: protocol,
                started-at: block-height,
                completed-at: u0,
                provider: tx-sender,
                status: "ongoing"
            }
        )
        (var-set treatment-nonce treatment-id)
        (update-stats "total-treatments")
        (ok treatment-id)
    )
)

;; Complete Treatment
(define-public (complete-treatment (treatment-id uint))
    (let
        (
            (treatment (unwrap! (map-get? treatments { treatment-id: treatment-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get provider treatment)) err-unauthorized)
        (asserts! (is-eq (get status treatment) "ongoing") err-unauthorized)
        (ok (map-set treatments
            { treatment-id: treatment-id }
            (merge treatment { status: "completed", completed-at: block-height })
        ))
    )
)

;; Monitor Patient Outcome
(define-public (monitor-outcome (diagnosis-id uint) (outcome-type (string-ascii 50)) 
                                (survival-months uint) (quality-score uint) (notes (string-ascii 300)))
    (let
        (
            (outcome-id (+ (var-get outcome-nonce) u1))
            (diagnosis (unwrap! (map-get? diagnoses { diagnosis-id: diagnosis-id }) err-not-found))
            (provider-data (unwrap! (map-get? providers { provider: tx-sender }) err-not-found))
        )
        (asserts! (get authorized provider-data) err-unauthorized)
        (asserts! (<= quality-score u100) err-invalid-stage)
        (map-set outcomes
            { outcome-id: outcome-id }
            {
                diagnosis-id: diagnosis-id,
                outcome-type: outcome-type,
                survival-months: survival-months,
                quality-score: quality-score,
                recorded-at: block-height,
                notes: notes
            }
        )
        (var-set outcome-nonce outcome-id)
        (update-stats "total-outcomes")
        (ok outcome-id)
    )
)

;; Update Diagnosis Status
(define-public (update-diagnosis-status (diagnosis-id uint) (new-status (string-ascii 20)))
    (let
        (
            (diagnosis (unwrap! (map-get? diagnoses { diagnosis-id: diagnosis-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get provider diagnosis)) err-unauthorized)
        (ok (map-set diagnoses
            { diagnosis-id: diagnosis-id }
            (merge diagnosis { status: new-status })
        ))
    )
)

;; Helper Functions

(define-private (update-stats (stat-type (string-ascii 50)))
    (let
        (
            (current-stat (default-to { count: u0, last-updated: u0 }
                (map-get? registry-stats { stat-type: stat-type })))
        )
        (map-set registry-stats
            { stat-type: stat-type }
            {
                count: (+ (get count current-stat) u1),
                last-updated: block-height
            }
        )
    )
)

;; Generate Registry Report (Read-Only)
(define-read-only (generate-report)
    {
        total-diagnoses: (default-to u0 (get count (map-get? registry-stats { stat-type: "total-diagnoses" }))),
        total-treatments: (default-to u0 (get count (map-get? registry-stats { stat-type: "total-treatments" }))),
        total-outcomes: (default-to u0 (get count (map-get? registry-stats { stat-type: "total-outcomes" })))
    }
)
