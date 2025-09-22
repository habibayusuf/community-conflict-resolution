
;; title: resolution-facilitation
;; version: 1.0.0
;; summary: Community conflict resolution facilitation system
;; description: This contract manages structured dialogue and resolution processes for community disputes,
;;              providing mediation session management, proposal tracking, and agreement finalization.

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_NOT_FOUND (err u201))
(define-constant ERR_INVALID_INPUT (err u202))
(define-constant ERR_SESSION_FULL (err u203))
(define-constant ERR_INVALID_STATUS (err u204))
(define-constant MAX_PARTICIPANTS u10)
(define-constant MAX_SESSIONS u50)

;; data vars
(define-data-var session-counter uint u0)
(define-data-var proposal-counter uint u0)
(define-data-var facilitator-counter uint u0)

;; data maps
(define-map mediation-sessions
    uint
    {
        conflict-id: uint,
        facilitator: principal,
        session-type: (string-ascii 30),
        status: (string-ascii 20),
        scheduled-at: uint,
        duration: uint,
        location: (string-utf8 200),
        participants: (list 10 principal),
        created-at: uint,
        completed-at: (optional uint),
        notes: (optional (string-utf8 500)),
        outcome: (optional (string-ascii 50))
    }
)

(define-map resolution-proposals
    uint
    {
        conflict-id: uint,
        session-id: uint,
        proposer: principal,
        proposal-text: (string-utf8 1000),
        proposal-type: (string-ascii 30),
        votes-for: uint,
        votes-against: uint,
        status: (string-ascii 20),
        created-at: uint,
        voting-deadline: uint
    }
)

(define-map proposal-votes
    { proposal-id: uint, voter: principal }
    { vote: bool, timestamp: uint }
)

(define-map facilitators
    principal
    {
        name: (string-utf8 100),
        specializations: (string-utf8 200),
        experience-years: uint,
        certifications: (string-utf8 200),
        availability: (string-utf8 100),
        max-capacity: uint,
        current-load: uint,
        rating: uint,
        sessions-conducted: uint
    }
)

(define-map conflict-sessions
    uint
    (list 50 uint)
)

(define-map session-progress
    uint
    {
        phase: (string-ascii 20),
        progress-percentage: uint,
        milestones: (list 10 (string-ascii 50)),
        next-steps: (string-utf8 300),
        blockers: (optional (string-utf8 200))
    }
)

(define-map dialogue-logs
    { session-id: uint, entry-id: uint }
    {
        speaker: principal,
        message: (string-utf8 500),
        timestamp: uint,
        message-type: (string-ascii 20)
    }
)

;; public functions
(define-public (register-facilitator
    (name (string-utf8 100))
    (specializations (string-utf8 200))
    (experience-years uint)
    (certifications (string-utf8 200))
    (availability (string-utf8 100))
    (max-capacity uint)
)
    (begin
        (asserts! (>= (len name) u2) ERR_INVALID_INPUT)
        (asserts! (> max-capacity u0) ERR_INVALID_INPUT)
        
        (map-set facilitators tx-sender {
            name: name,
            specializations: specializations,
            experience-years: experience-years,
            certifications: certifications,
            availability: availability,
            max-capacity: max-capacity,
            current-load: u0,
            rating: u0,
            sessions-conducted: u0
        })
        
        (var-set facilitator-counter (+ (var-get facilitator-counter) u1))
        
        (ok true)
    )
)

(define-public (schedule-session
    (conflict-id uint)
    (session-type (string-ascii 30))
    (scheduled-at uint)
    (duration uint)
    (location (string-utf8 200))
    (participants (list 10 principal))
)
    (let (
        (session-id (+ (var-get session-counter) u1))
        (facilitator-info (map-get? facilitators tx-sender))
    )
        (asserts! (is-some facilitator-info) ERR_UNAUTHORIZED)
        (asserts! (> scheduled-at block-height) ERR_INVALID_INPUT)
        (asserts! (<= (len participants) MAX_PARTICIPANTS) ERR_SESSION_FULL)
        
        ;; Create session
        (map-set mediation-sessions session-id {
            conflict-id: conflict-id,
            facilitator: tx-sender,
            session-type: session-type,
            status: "scheduled",
            scheduled-at: scheduled-at,
            duration: duration,
            location: location,
            participants: participants,
            created-at: block-height,
            completed-at: none,
            notes: none,
            outcome: none
        })
        
        ;; Add to conflict sessions
        (let (
            (current-sessions (default-to (list) (map-get? conflict-sessions conflict-id)))
        )
            (map-set conflict-sessions conflict-id 
                (unwrap! (as-max-len? (append current-sessions session-id) u50) ERR_INVALID_INPUT))
        )
        
        ;; Initialize progress tracking
        (map-set session-progress session-id {
            phase: "preparation",
            progress-percentage: u0,
            milestones: (list),
            next-steps: u"Prepare participants and gather materials",
            blockers: none
        })
        
        (var-set session-counter session-id)
        
        (ok session-id)
    )
)

(define-public (start-session
    (session-id uint)
)
    (let (
        (session (unwrap! (map-get? mediation-sessions session-id) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender (get facilitator session)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status session) "scheduled") ERR_INVALID_STATUS)
        
        (map-set mediation-sessions session-id (merge session {
            status: "in-progress"
        }))
        
        (map-set session-progress session-id {
            phase: "opening",
            progress-percentage: u10,
            milestones: (list "session-started"),
            next-steps: u"Introduction and ground rules",
            blockers: none
        })
        
        (ok true)
    )
)

(define-public (add-dialogue-entry
    (session-id uint)
    (message (string-utf8 500))
    (message-type (string-ascii 20))
)
    (let (
        (session (unwrap! (map-get? mediation-sessions session-id) ERR_NOT_FOUND))
        (entry-id u1) ;; Simplified for demonstration
    )
        (asserts! (or (is-eq tx-sender (get facilitator session))
                      (is-some (index-of (get participants session) tx-sender))) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status session) "in-progress") ERR_INVALID_STATUS)
        
        (map-set dialogue-logs { session-id: session-id, entry-id: entry-id } {
            speaker: tx-sender,
            message: message,
            timestamp: block-height,
            message-type: message-type
        })
        
        (ok true)
    )
)

(define-public (submit-resolution-proposal
    (conflict-id uint)
    (session-id uint)
    (proposal-text (string-utf8 1000))
    (proposal-type (string-ascii 30))
    (voting-deadline uint)
)
    (let (
        (proposal-id (+ (var-get proposal-counter) u1))
        (session (unwrap! (map-get? mediation-sessions session-id) ERR_NOT_FOUND))
    )
        (asserts! (is-some (index-of (get participants session) tx-sender)) ERR_UNAUTHORIZED)
        (asserts! (> voting-deadline block-height) ERR_INVALID_INPUT)
        (asserts! (>= (len proposal-text) u10) ERR_INVALID_INPUT)
        
        (map-set resolution-proposals proposal-id {
            conflict-id: conflict-id,
            session-id: session-id,
            proposer: tx-sender,
            proposal-text: proposal-text,
            proposal-type: proposal-type,
            votes-for: u0,
            votes-against: u0,
            status: "active",
            created-at: block-height,
            voting-deadline: voting-deadline
        })
        
        (var-set proposal-counter proposal-id)
        
        (ok proposal-id)
    )
)

(define-public (vote-on-proposal
    (proposal-id uint)
    (vote bool)
)
    (let (
        (proposal (unwrap! (map-get? resolution-proposals proposal-id) ERR_NOT_FOUND))
        (session (unwrap! (map-get? mediation-sessions (get session-id proposal)) ERR_NOT_FOUND))
    )
        (asserts! (is-some (index-of (get participants session) tx-sender)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status proposal) "active") ERR_INVALID_STATUS)
        (asserts! (< block-height (get voting-deadline proposal)) ERR_INVALID_INPUT)
        
        ;; Record vote
        (map-set proposal-votes { proposal-id: proposal-id, voter: tx-sender } {
            vote: vote,
            timestamp: block-height
        })
        
        ;; Update vote counts
        (if vote
            (map-set resolution-proposals proposal-id (merge proposal {
                votes-for: (+ (get votes-for proposal) u1)
            }))
            (map-set resolution-proposals proposal-id (merge proposal {
                votes-against: (+ (get votes-against proposal) u1)
            }))
        )
        
        (ok true)
    )
)

(define-public (finalize-proposal
    (proposal-id uint)
)
    (let (
        (proposal (unwrap! (map-get? resolution-proposals proposal-id) ERR_NOT_FOUND))
        (session (unwrap! (map-get? mediation-sessions (get session-id proposal)) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender (get facilitator session)) ERR_UNAUTHORIZED)
        (asserts! (>= block-height (get voting-deadline proposal)) ERR_INVALID_INPUT)
        
        (let (
            (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
            (majority-needed (/ (len (get participants session)) u2))
        )
            (if (> (get votes-for proposal) majority-needed)
                (map-set resolution-proposals proposal-id (merge proposal {
                    status: "accepted"
                }))
                (map-set resolution-proposals proposal-id (merge proposal {
                    status: "rejected"
                }))
            )
        )
        
        (ok true)
    )
)

(define-public (complete-session
    (session-id uint)
    (outcome (string-ascii 50))
    (notes (string-utf8 500))
)
    (let (
        (session (unwrap! (map-get? mediation-sessions session-id) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender (get facilitator session)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status session) "in-progress") ERR_INVALID_STATUS)
        
        (map-set mediation-sessions session-id (merge session {
            status: "completed",
            completed-at: (some block-height),
            outcome: (some outcome),
            notes: (some notes)
        }))
        
        (map-set session-progress session-id {
            phase: "completed",
            progress-percentage: u100,
            milestones: (list "session-started" "dialogue-phase" "proposal-phase" "session-completed"),
            next-steps: u"Follow-up and monitoring",
            blockers: none
        })
        
        ;; Update facilitator stats
        (update-facilitator-stats tx-sender)
        
        (ok true)
    )
)

(define-public (update-session-progress
    (session-id uint)
    (phase (string-ascii 20))
    (progress-percentage uint)
    (next-steps (string-utf8 300))
    (blockers (optional (string-utf8 200)))
)
    (let (
        (session (unwrap! (map-get? mediation-sessions session-id) ERR_NOT_FOUND))
        (current-progress (unwrap! (map-get? session-progress session-id) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender (get facilitator session)) ERR_UNAUTHORIZED)
        (asserts! (<= progress-percentage u100) ERR_INVALID_INPUT)
        
        (map-set session-progress session-id {
            phase: phase,
            progress-percentage: progress-percentage,
            milestones: (get milestones current-progress),
            next-steps: next-steps,
            blockers: blockers
        })
        
        (ok true)
    )
)

;; read only functions
(define-read-only (get-session (session-id uint))
    (map-get? mediation-sessions session-id)
)

(define-read-only (get-proposal (proposal-id uint))
    (map-get? resolution-proposals proposal-id)
)

(define-read-only (get-facilitator (facilitator principal))
    (map-get? facilitators facilitator)
)

(define-read-only (get-conflict-sessions (conflict-id uint))
    (map-get? conflict-sessions conflict-id)
)

(define-read-only (get-session-progress (session-id uint))
    (map-get? session-progress session-id)
)

(define-read-only (get-dialogue-entry (session-id uint) (entry-id uint))
    (map-get? dialogue-logs { session-id: session-id, entry-id: entry-id })
)

(define-read-only (get-proposal-vote (proposal-id uint) (voter principal))
    (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-active-proposals (session-id uint))
    (filter-proposals-by-session-and-status session-id "active")
)

(define-read-only (get-sessions-by-facilitator (facilitator principal))
    (filter-sessions-by-facilitator facilitator)
)

;; private functions
(define-private (update-facilitator-stats (facilitator principal))
    (let (
        (current-info (unwrap! (map-get? facilitators facilitator) false))
    )
        (map-set facilitators facilitator (merge current-info {
            sessions-conducted: (+ (get sessions-conducted current-info) u1)
        }))
        true
    )
)

(define-private (filter-proposals-by-session-and-status 
    (session-id uint) 
    (status (string-ascii 20))
)
    ;; Simplified implementation - in practice would iterate through proposals
    (list)
)

(define-private (filter-sessions-by-facilitator (facilitator principal))
    ;; Simplified implementation - in practice would iterate through sessions
    (list)
)

