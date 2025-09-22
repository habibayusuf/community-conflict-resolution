
;; title: agreement-monitoring
;; version: 1.0.0
;; summary: Community conflict resolution agreement monitoring system
;; description: This contract monitors compliance with conflict resolution agreements,
;;              tracking violations, enforcement actions, and performance metrics.

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_NOT_FOUND (err u301))
(define-constant ERR_INVALID_INPUT (err u302))
(define-constant ERR_AGREEMENT_NOT_ACTIVE (err u303))
(define-constant ERR_ALREADY_REPORTED (err u304))
(define-constant COMPLIANCE_CHECK_INTERVAL u144) ;; ~24 hours in blocks

;; data vars
(define-data-var agreement-counter uint u0)
(define-data-var violation-counter uint u0)
(define-data-var monitor-counter uint u0)

;; data maps
(define-map agreements
    uint
    {
        conflict-id: uint,
        parties: (list 10 principal),
        agreement-text: (string-utf8 2000),
        terms: (list 20 (string-utf8 200)),
        start-date: uint,
        end-date: (optional uint),
        status: (string-ascii 20),
        compliance-score: uint,
        created-by: principal,
        witnesses: (list 5 principal),
        enforcement-mechanism: (string-ascii 50)
    }
)

(define-map agreement-signatures
    { agreement-id: uint, signer: principal }
    {
        signed: bool,
        signature-timestamp: uint,
        digital-signature: (optional (string-ascii 128))
    }
)

(define-map compliance-reports
    uint
    {
        agreement-id: uint,
        reporter: principal,
        report-type: (string-ascii 30),
        compliance-status: (string-ascii 20),
        evidence: (optional (string-utf8 500)),
        timestamp: uint,
        verified: bool,
        verifier: (optional principal)
    }
)

(define-map violations
    uint
    {
        agreement-id: uint,
        violator: principal,
        violation-type: (string-ascii 50),
        description: (string-utf8 500),
        severity: (string-ascii 20),
        reported-by: principal,
        reported-at: uint,
        status: (string-ascii 30),
        resolution-action: (optional (string-utf8 300))
    }
)

(define-map monitors
    principal
    {
        name: (string-utf8 100),
        specialization: (string-utf8 200),
        active-agreements: (list 20 uint),
        monitoring-capacity: uint,
        reputation-score: uint,
        reports-submitted: uint,
        accuracy-rate: uint
    }
)

(define-map agreement-milestones
    { agreement-id: uint, milestone-id: uint }
    {
        description: (string-utf8 200),
        due-date: uint,
        responsible-party: principal,
        completed: bool,
        completion-date: (optional uint),
        evidence: (optional (string-utf8 300))
    }
)

(define-map enforcement-actions
    uint
    {
        agreement-id: uint,
        violation-id: uint,
        action-type: (string-ascii 30),
        target-party: principal,
        action-description: (string-utf8 500),
        initiated-by: principal,
        initiated-at: uint,
        status: (string-ascii 20),
        completion-date: (optional uint)
    }
)

(define-map party-performance
    { agreement-id: uint, party: principal }
    {
        compliance-score: uint,
        violations-count: uint,
        milestones-completed: uint,
        milestones-missed: uint,
        last-activity: uint
    }
)

;; public functions
(define-public (create-agreement
    (conflict-id uint)
    (parties (list 10 principal))
    (agreement-text (string-utf8 2000))
    (terms (list 20 (string-utf8 200)))
    (end-date (optional uint))
    (witnesses (list 5 principal))
    (enforcement-mechanism (string-ascii 50))
)
    (let (
        (agreement-id (+ (var-get agreement-counter) u1))
    )
        (asserts! (>= (len parties) u2) ERR_INVALID_INPUT)
        (asserts! (>= (len agreement-text) u20) ERR_INVALID_INPUT)
        (asserts! (> (len terms) u0) ERR_INVALID_INPUT)
        
        (map-set agreements agreement-id {
            conflict-id: conflict-id,
            parties: parties,
            agreement-text: agreement-text,
            terms: terms,
            start-date: block-height,
            end-date: end-date,
            status: "pending-signatures",
            compliance-score: u100,
            created-by: tx-sender,
            witnesses: witnesses,
            enforcement-mechanism: enforcement-mechanism
        })
        
        ;; Initialize performance tracking for all parties
        (initialize-party-performance agreement-id parties)
        
        (var-set agreement-counter agreement-id)
        
        (ok agreement-id)
    )
)

(define-public (sign-agreement
    (agreement-id uint)
    (digital-signature (optional (string-ascii 128)))
)
    (let (
        (agreement (unwrap! (map-get? agreements agreement-id) ERR_NOT_FOUND))
    )
        (asserts! (is-some (index-of (get parties agreement) tx-sender)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status agreement) "pending-signatures") ERR_INVALID_INPUT)
        
        (map-set agreement-signatures { agreement-id: agreement-id, signer: tx-sender } {
            signed: true,
            signature-timestamp: block-height,
            digital-signature: digital-signature
        })
        
        ;; Check if all parties have signed
        (let (
            (signature-check (all-parties-signed agreement-id (get parties agreement)))
        )
            (if (get all-signed signature-check)
                (map-set agreements agreement-id (merge agreement {
                    status: "active"
                }))
                true
            )
        )
        
        (ok true)
    )
)

(define-public (register-monitor
    (name (string-utf8 100))
    (specialization (string-utf8 200))
    (monitoring-capacity uint)
)
    (begin
        (asserts! (>= (len name) u2) ERR_INVALID_INPUT)
        (asserts! (> monitoring-capacity u0) ERR_INVALID_INPUT)
        
        (map-set monitors tx-sender {
            name: name,
            specialization: specialization,
            active-agreements: (list),
            monitoring-capacity: monitoring-capacity,
            reputation-score: u100,
            reports-submitted: u0,
            accuracy-rate: u100
        })
        
        (var-set monitor-counter (+ (var-get monitor-counter) u1))
        
        (ok true)
    )
)

(define-public (submit-compliance-report
    (agreement-id uint)
    (report-type (string-ascii 30))
    (compliance-status (string-ascii 20))
    (evidence (optional (string-utf8 500)))
)
    (let (
        (agreement (unwrap! (map-get? agreements agreement-id) ERR_NOT_FOUND))
        (monitor-info (map-get? monitors tx-sender))
    )
        (asserts! (is-some monitor-info) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status agreement) "active") ERR_AGREEMENT_NOT_ACTIVE)
        
        (let (
            (report-id (+ (var-get violation-counter) u1))
        )
            (map-set compliance-reports report-id {
                agreement-id: agreement-id,
                reporter: tx-sender,
                report-type: report-type,
                compliance-status: compliance-status,
                evidence: evidence,
                timestamp: block-height,
                verified: false,
                verifier: none
            })
            
            ;; Update monitor stats
            (update-monitor-stats tx-sender)
            
            (ok report-id)
        )
    )
)

(define-public (report-violation
    (agreement-id uint)
    (violator principal)
    (violation-type (string-ascii 50))
    (description (string-utf8 500))
    (severity (string-ascii 20))
)
    (let (
        (agreement (unwrap! (map-get? agreements agreement-id) ERR_NOT_FOUND))
        (violation-id (+ (var-get violation-counter) u1))
    )
        (asserts! (or (is-some (index-of (get parties agreement) tx-sender))
                      (is-some (map-get? monitors tx-sender))) ERR_UNAUTHORIZED)
        (asserts! (is-some (index-of (get parties agreement) violator)) ERR_INVALID_INPUT)
        (asserts! (is-eq (get status agreement) "active") ERR_AGREEMENT_NOT_ACTIVE)
        
        (map-set violations violation-id {
            agreement-id: agreement-id,
            violator: violator,
            violation-type: violation-type,
            description: description,
            severity: severity,
            reported-by: tx-sender,
            reported-at: block-height,
            status: "reported",
            resolution-action: none
        })
        
        ;; Update party performance
        (update-party-violation agreement-id violator)
        
        ;; Update agreement compliance score
        (update-agreement-compliance agreement-id false)
        
        (var-set violation-counter violation-id)
        
        (ok violation-id)
    )
)

(define-public (create-milestone
    (agreement-id uint)
    (milestone-id uint)
    (description (string-utf8 200))
    (due-date uint)
    (responsible-party principal)
)
    (let (
        (agreement (unwrap! (map-get? agreements agreement-id) ERR_NOT_FOUND))
    )
        (asserts! (or (is-eq tx-sender (get created-by agreement))
                      (is-eq tx-sender CONTRACT_OWNER)) ERR_UNAUTHORIZED)
        (asserts! (is-some (index-of (get parties agreement) responsible-party)) ERR_INVALID_INPUT)
        (asserts! (> due-date block-height) ERR_INVALID_INPUT)
        
        (map-set agreement-milestones { agreement-id: agreement-id, milestone-id: milestone-id } {
            description: description,
            due-date: due-date,
            responsible-party: responsible-party,
            completed: false,
            completion-date: none,
            evidence: none
        })
        
        (ok true)
    )
)

(define-public (complete-milestone
    (agreement-id uint)
    (milestone-id uint)
    (evidence (optional (string-utf8 300)))
)
    (let (
        (milestone (unwrap! (map-get? agreement-milestones { agreement-id: agreement-id, milestone-id: milestone-id }) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender (get responsible-party milestone)) ERR_UNAUTHORIZED)
        (asserts! (not (get completed milestone)) ERR_INVALID_INPUT)
        
        (map-set agreement-milestones { agreement-id: agreement-id, milestone-id: milestone-id } (merge milestone {
            completed: true,
            completion-date: (some block-height),
            evidence: evidence
        }))
        
        ;; Update party performance
        (update-party-milestone agreement-id tx-sender true)
        
        ;; Update agreement compliance score
        (update-agreement-compliance agreement-id true)
        
        (ok true)
    )
)

(define-public (initiate-enforcement-action
    (agreement-id uint)
    (violation-id uint)
    (action-type (string-ascii 30))
    (target-party principal)
    (action-description (string-utf8 500))
)
    (let (
        (agreement (unwrap! (map-get? agreements agreement-id) ERR_NOT_FOUND))
        (violation (unwrap! (map-get? violations violation-id) ERR_NOT_FOUND))
        (action-id (+ (var-get violation-counter) u1))
    )
        (asserts! (or (is-eq tx-sender CONTRACT_OWNER)
                      (is-some (index-of (get witnesses agreement) tx-sender))) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get agreement-id violation) agreement-id) ERR_INVALID_INPUT)
        
        (map-set enforcement-actions action-id {
            agreement-id: agreement-id,
            violation-id: violation-id,
            action-type: action-type,
            target-party: target-party,
            action-description: action-description,
            initiated-by: tx-sender,
            initiated-at: block-height,
            status: "initiated",
            completion-date: none
        })
        
        (ok action-id)
    )
)

(define-public (verify-compliance-report
    (report-id uint)
    (verified bool)
)
    (let (
        (report (unwrap! (map-get? compliance-reports report-id) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (not (get verified report)) ERR_INVALID_INPUT)
        
        (map-set compliance-reports report-id (merge report {
            verified: verified,
            verifier: (some tx-sender)
        }))
        
        ;; Update monitor accuracy if verified
        (if verified
            (update-monitor-accuracy (get reporter report) true)
            (update-monitor-accuracy (get reporter report) false)
        )
        
        (ok true)
    )
)

;; read only functions
(define-read-only (get-agreement (agreement-id uint))
    (map-get? agreements agreement-id)
)

(define-read-only (get-agreement-signature (agreement-id uint) (signer principal))
    (map-get? agreement-signatures { agreement-id: agreement-id, signer: signer })
)

(define-read-only (get-compliance-report (report-id uint))
    (map-get? compliance-reports report-id)
)

(define-read-only (get-violation (violation-id uint))
    (map-get? violations violation-id)
)

(define-read-only (get-monitor (monitor principal))
    (map-get? monitors monitor)
)

(define-read-only (get-milestone (agreement-id uint) (milestone-id uint))
    (map-get? agreement-milestones { agreement-id: agreement-id, milestone-id: milestone-id })
)

(define-read-only (get-enforcement-action (action-id uint))
    (map-get? enforcement-actions action-id)
)

(define-read-only (get-party-performance (agreement-id uint) (party principal))
    (map-get? party-performance { agreement-id: agreement-id, party: party })
)

(define-read-only (get-agreement-status (agreement-id uint))
    (match (map-get? agreements agreement-id)
        agreement (get status agreement)
        "not-found"
    )
)

(define-read-only (get-compliance-score (agreement-id uint))
    (match (map-get? agreements agreement-id)
        agreement (get compliance-score agreement)
        u0
    )
)

;; private functions
(define-private (initialize-party-performance (agreement-id uint) (parties (list 10 principal)))
    (fold init-party-performance-entry parties agreement-id)
)

(define-private (init-party-performance-entry (party principal) (agreement-id uint))
    (begin
        (map-set party-performance { agreement-id: agreement-id, party: party } {
            compliance-score: u100,
            violations-count: u0,
            milestones-completed: u0,
            milestones-missed: u0,
            last-activity: block-height
        })
        agreement-id
    )
)

(define-private (all-parties-signed (agreement-id uint) (parties (list 10 principal)))
    (fold check-party-signature parties { agreement-id: agreement-id, all-signed: true })
)

(define-private (check-party-signature (party principal) (state { agreement-id: uint, all-signed: bool }))
    {
        agreement-id: (get agreement-id state),
        all-signed: (and (get all-signed state)
                        (is-some (map-get? agreement-signatures { agreement-id: (get agreement-id state), signer: party })))
    }
)

(define-private (update-party-violation (agreement-id uint) (violator principal))
    (let (
        (current-performance (default-to 
            {compliance-score: u100, violations-count: u0, milestones-completed: u0, milestones-missed: u0, last-activity: block-height}
            (map-get? party-performance { agreement-id: agreement-id, party: violator })
        ))
    )
        (map-set party-performance { agreement-id: agreement-id, party: violator } (merge current-performance {
            violations-count: (+ (get violations-count current-performance) u1),
            compliance-score: (if (> (get compliance-score current-performance) u10) 
                                  (- (get compliance-score current-performance) u10) 
                                  u0),
            last-activity: block-height
        }))
    )
)

(define-private (update-party-milestone (agreement-id uint) (party principal) (completed bool))
    (let (
        (current-performance (default-to 
            {compliance-score: u100, violations-count: u0, milestones-completed: u0, milestones-missed: u0, last-activity: block-height}
            (map-get? party-performance { agreement-id: agreement-id, party: party })
        ))
    )
        (if completed
            (map-set party-performance { agreement-id: agreement-id, party: party } (merge current-performance {
                milestones-completed: (+ (get milestones-completed current-performance) u1),
                compliance-score: (if (< (get compliance-score current-performance) u95) 
                                      (+ (get compliance-score current-performance) u5) 
                                      u100),
                last-activity: block-height
            }))
            (map-set party-performance { agreement-id: agreement-id, party: party } (merge current-performance {
                milestones-missed: (+ (get milestones-missed current-performance) u1),
                compliance-score: (if (> (get compliance-score current-performance) u5) 
                                      (- (get compliance-score current-performance) u5) 
                                      u0),
                last-activity: block-height
            }))
        )
    )
)

(define-private (update-agreement-compliance (agreement-id uint) (positive bool))
    (let (
        (agreement (unwrap! (map-get? agreements agreement-id) false))
    )
        (if positive
            (map-set agreements agreement-id (merge agreement {
                compliance-score: (if (< (get compliance-score agreement) u98) 
                                      (+ (get compliance-score agreement) u2) 
                                      u100)
            }))
            (map-set agreements agreement-id (merge agreement {
                compliance-score: (if (> (get compliance-score agreement) u3) 
                                      (- (get compliance-score agreement) u3) 
                                      u0)
            }))
        )
        true
    )
)

(define-private (update-monitor-stats (monitor principal))
    (let (
        (current-stats (unwrap! (map-get? monitors monitor) false))
    )
        (map-set monitors monitor (merge current-stats {
            reports-submitted: (+ (get reports-submitted current-stats) u1)
        }))
        true
    )
)

(define-private (update-monitor-accuracy (monitor principal) (accurate bool))
    (let (
        (current-stats (unwrap! (map-get? monitors monitor) false))
        (current-accuracy (get accuracy-rate current-stats))
    )
        (if accurate
            (map-set monitors monitor (merge current-stats {
                accuracy-rate: (if (< current-accuracy u98) (+ current-accuracy u2) u100)
            }))
            (map-set monitors monitor (merge current-stats {
                accuracy-rate: (if (> current-accuracy u5) (- current-accuracy u5) u0)
            }))
        )
        true
    )
)

