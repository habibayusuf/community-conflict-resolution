
;; title: conflict-intake
;; version: 1.0.0
;; summary: Community conflict intake and assessment system
;; description: This contract manages the intake and initial assessment of community conflicts,
;;              providing a structured way to submit, categorize, and route disputes for resolution.

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_INPUT (err u102))
(define-constant ERR_CONFLICT_EXISTS (err u103))
(define-constant ERR_INSUFFICIENT_DEPOSIT (err u104))
(define-constant MINIMUM_DEPOSIT u1000000) ;; 1 STX in microSTX

;; data vars
(define-data-var conflict-counter uint u0)
(define-data-var system-active bool true)

;; data maps
(define-map conflicts
    uint
    {
        complainant: principal,
        respondent: (optional principal),
        title: (string-utf8 200),
        description: (string-utf8 1000),
        category: (string-ascii 50),
        severity: (string-ascii 20),
        status: (string-ascii 30),
        created-at: uint,
        updated-at: uint,
        deposit-amount: uint,
        anonymous: bool,
        location: (optional (string-utf8 200)),
        evidence-hash: (optional (string-ascii 64))
    }
)

(define-map conflict-participants
    uint
    (list 10 principal)
)

(define-map user-conflicts
    principal
    (list 50 uint)
)

(define-map conflict-assessments
    uint
    {
        assessor: principal,
        priority: (string-ascii 20),
        resolution-path: (string-ascii 50),
        estimated-duration: uint,
        required-skills: (string-utf8 200),
        assessed-at: uint
    }
)

(define-map user-stats
    principal
    {
        conflicts-filed: uint,
        conflicts-responded: uint,
        reputation-score: uint,
        last-activity: uint
    }
)

;; public functions
(define-public (submit-conflict 
    (respondent (optional principal))
    (title (string-utf8 200))
    (description (string-utf8 1000))
    (category (string-ascii 50))
    (severity (string-ascii 20))
    (anonymous bool)
    (location (optional (string-utf8 200)))
    (evidence-hash (optional (string-ascii 64)))
)
    (let (
        (conflict-id (+ (var-get conflict-counter) u1))
        (deposit (stx-get-balance tx-sender))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (>= (len title) u5) ERR_INVALID_INPUT)
        (asserts! (>= (len description) u10) ERR_INVALID_INPUT)
        (asserts! (>= deposit MINIMUM_DEPOSIT) ERR_INSUFFICIENT_DEPOSIT)
        
        ;; Transfer deposit to contract
        (try! (stx-transfer? MINIMUM_DEPOSIT tx-sender (as-contract tx-sender)))
        
        ;; Create conflict record
        (map-set conflicts conflict-id {
            complainant: tx-sender,
            respondent: respondent,
            title: title,
            description: description,
            category: category,
            severity: severity,
            status: "submitted",
            created-at: block-height,
            updated-at: block-height,
            deposit-amount: MINIMUM_DEPOSIT,
            anonymous: anonymous,
            location: location,
            evidence-hash: evidence-hash
        })
        
        ;; Update participants
        (match respondent
            resp-principal (map-set conflict-participants conflict-id (list tx-sender resp-principal))
            (map-set conflict-participants conflict-id (list tx-sender))
        )
        
        ;; Update user conflicts list
        (let (
            (current-list (default-to (list) (map-get? user-conflicts tx-sender)))
        )
            (map-set user-conflicts tx-sender (unwrap! (as-max-len? (append current-list conflict-id) u50) ERR_INVALID_INPUT))
        )
        
        ;; Update counter
        (var-set conflict-counter conflict-id)
        
        ;; Update user stats
        (update-user-stats tx-sender "filed")
        
        (ok conflict-id)
    )
)

(define-public (assess-conflict
    (conflict-id uint)
    (priority (string-ascii 20))
    (resolution-path (string-ascii 50))
    (estimated-duration uint)
    (required-skills (string-utf8 200))
)
    (let (
        (conflict (unwrap! (map-get? conflicts conflict-id) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status conflict) "submitted") ERR_INVALID_INPUT)
        
        ;; Create assessment
        (map-set conflict-assessments conflict-id {
            assessor: tx-sender,
            priority: priority,
            resolution-path: resolution-path,
            estimated-duration: estimated-duration,
            required-skills: required-skills,
            assessed-at: block-height
        })
        
        ;; Update conflict status
        (map-set conflicts conflict-id (merge conflict {
            status: "assessed",
            updated-at: block-height
        }))
        
        (ok true)
    )
)

(define-public (update-conflict-status
    (conflict-id uint)
    (new-status (string-ascii 30))
)
    (let (
        (conflict (unwrap! (map-get? conflicts conflict-id) ERR_NOT_FOUND))
    )
        (asserts! (or (is-eq tx-sender CONTRACT_OWNER)
                      (is-eq tx-sender (get complainant conflict))) ERR_UNAUTHORIZED)
        
        (map-set conflicts conflict-id (merge conflict {
            status: new-status,
            updated-at: block-height
        }))
        
        (ok true)
    )
)

(define-public (add-participant
    (conflict-id uint)
    (participant principal)
)
    (let (
        (conflict (unwrap! (map-get? conflicts conflict-id) ERR_NOT_FOUND))
        (current-participants (default-to (list) (map-get? conflict-participants conflict-id)))
    )
        (asserts! (or (is-eq tx-sender CONTRACT_OWNER)
                      (is-eq tx-sender (get complainant conflict))) ERR_UNAUTHORIZED)
        
        (map-set conflict-participants conflict-id 
            (unwrap! (as-max-len? (append current-participants participant) u10) ERR_INVALID_INPUT))
        
        (ok true)
    )
)

(define-public (withdraw-deposit
    (conflict-id uint)
)
    (let (
        (conflict (unwrap! (map-get? conflicts conflict-id) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender (get complainant conflict)) ERR_UNAUTHORIZED)
        (asserts! (or (is-eq (get status conflict) "resolved")
                      (is-eq (get status conflict) "cancelled")) ERR_INVALID_INPUT)
        
        ;; Return deposit to complainant
        (try! (as-contract (stx-transfer? (get deposit-amount conflict) tx-sender (get complainant conflict))))
        
        (ok true)
    )
)

(define-public (toggle-system
    (active bool)
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (var-set system-active active)
        (ok true)
    )
)

;; read only functions
(define-read-only (get-conflict (conflict-id uint))
    (map-get? conflicts conflict-id)
)

(define-read-only (get-conflict-assessment (conflict-id uint))
    (map-get? conflict-assessments conflict-id)
)

(define-read-only (get-conflict-participants (conflict-id uint))
    (map-get? conflict-participants conflict-id)
)

(define-read-only (get-user-conflicts (user principal))
    (map-get? user-conflicts user)
)

(define-read-only (get-user-stats (user principal))
    (map-get? user-stats user)
)

(define-read-only (get-total-conflicts)
    (var-get conflict-counter)
)

(define-read-only (get-system-status)
    (var-get system-active)
)

(define-read-only (get-conflicts-by-status (status (string-ascii 30)))
    ;; Simplified implementation - returns empty list
    (list)
)

(define-read-only (get-conflicts-by-category (category (string-ascii 50)))
    ;; Simplified implementation - returns empty list
    (list)
)

;; private functions
(define-private (update-user-stats (user principal) (action (string-ascii 10)))
    (let (
        (current-stats (default-to 
            {conflicts-filed: u0, conflicts-responded: u0, reputation-score: u50, last-activity: u0}
            (map-get? user-stats user)
        ))
    )
        (if (is-eq action "filed")
            (map-set user-stats user (merge current-stats {
                conflicts-filed: (+ (get conflicts-filed current-stats) u1),
                last-activity: block-height
            }))
            (map-set user-stats user (merge current-stats {
                conflicts-responded: (+ (get conflicts-responded current-stats) u1),
                last-activity: block-height
            }))
        )
    )
)

;; Filtering functions removed to avoid interdependency issues
;; In production, these would be implemented with proper iteration logic

