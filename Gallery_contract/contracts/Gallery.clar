;; Gallery - Fine Art Provenance and Authenticity Chain
;; Tracks exhibition history, conservation records, and unbroken ownership lineage on-chain

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-AUTHORIZED         (err u100))
(define-constant ERR-ARTWORK-NOT-FOUND      (err u101))
(define-constant ERR-ARTWORK-EXISTS         (err u102))
(define-constant ERR-INVALID-PARAMS         (err u103))
(define-constant ERR-NOT-OWNER              (err u104))
(define-constant ERR-NOT-REGISTRAR          (err u105))
(define-constant ERR-NOT-CONSERVATOR        (err u106))
(define-constant ERR-TRANSFER-PENDING       (err u107))
(define-constant ERR-NO-PENDING-TRANSFER    (err u108))
(define-constant ERR-SAME-OWNER             (err u109))
(define-constant ERR-EXHIBITION-NOT-FOUND   (err u110))
(define-constant ERR-RECORD-NOT-FOUND       (err u111))
(define-constant ERR-ARTWORK-STOLEN         (err u112))
(define-constant ERR-EXHIBITION-CLOSED      (err u113))
(define-constant ERR-MAX-REACHED            (err u114))

;; Role identifiers
(define-constant ROLE-REGISTRAR   u1)
(define-constant ROLE-CONSERVATOR u2)
(define-constant ROLE-APPRAISER   u3)

;; Artwork status
(define-constant STATUS-ACTIVE    u1)
(define-constant STATUS-STOLEN    u2)
(define-constant STATUS-LOST      u3)
(define-constant STATUS-DESTROYED u4)

;; Condition grades (1 = poor, 5 = excellent)
(define-constant CONDITION-POOR      u1)
(define-constant CONDITION-FAIR      u2)
(define-constant CONDITION-GOOD      u3)
(define-constant CONDITION-VERY-GOOD u4)
(define-constant CONDITION-EXCELLENT u5)

;; Limits
(define-constant MAX-OWNERS-HISTORY       u200)
(define-constant MAX-EXHIBITIONS-PER-ART  u100)
(define-constant MAX-CONSERVATION-RECORDS u200)

;; ============================================================
;; DATA MAPS AND VARS
;; ============================================================

;; Global counters
(define-data-var next-artwork-id      uint u1)
(define-data-var next-exhibition-id   uint u1)
(define-data-var next-conservation-id uint u1)

;; Role assignments: principal + role-id -> active bool
(define-map roles
  { principal: principal, role: uint }
  { active: bool }
)

;; Core artwork registry
(define-map artworks
  { artwork-id: uint }
  {
    title:              (string-ascii 128),
    artist:             (string-ascii 64),
    creation-year:      uint,
    medium:             (string-ascii 64),
    dimensions:         (string-ascii 64),
    edition:            (string-ascii 32),  ;; e.g. "1/1", "3/10", "unique"
    provenance-hash:    (buff 32),          ;; SHA-256 of external provenance document
    current-owner:      principal,
    status:             uint,               ;; STATUS-ACTIVE, STATUS-STOLEN, etc.
    condition:          uint,               ;; 1-5 grade
    registered-by:      principal,
    registered-at:      uint,               ;; stacks-block-height at registration
    last-updated-at:    uint,
    owner-count:        uint,               ;; total number of ownership records
    exhibition-count:   uint,
    conservation-count: uint
  }
)

;; Ownership lineage: artwork-id + index -> ownership record
(define-map ownership-history
  { artwork-id: uint, index: uint }
  {
    owner:           principal,
    acquired-at:     uint,   ;; stacks-block-height when ownership began
    relinquished-at: uint,   ;; block when sold/transferred (0 = current owner)
    price-ustx:      uint,   ;; 0 = undisclosed / gift / inheritance
    notes:           (string-ascii 256)
  }
)

;; Pending two-step transfer requests
(define-map pending-transfers
  { artwork-id: uint }
  {
    from:         principal,
    to:           principal,
    price-ustx:   uint,
    notes:        (string-ascii 256),
    initiated-at: uint
  }
)

;; Exhibition records
(define-map exhibitions
  { exhibition-id: uint }
  {
    artwork-id:  uint,
    venue:       (string-ascii 128),
    curator:     principal,
    start-block: uint,
    end-block:   uint,   ;; 0 = still open / ongoing
    notes:       (string-ascii 256),
    recorded-by: principal,
    recorded-at: uint
  }
)

;; Per-artwork exhibition index (artwork-id + local-index -> exhibition-id)
(define-map artwork-exhibitions
  { artwork-id: uint, index: uint }
  { exhibition-id: uint }
)

;; Conservation records
(define-map conservation-records
  { conservation-id: uint }
  {
    artwork-id:       uint,
    conservator:      principal,
    work-type:        (string-ascii 64),   ;; e.g. "cleaning", "structural repair"
    work-description: (string-ascii 256),
    condition-before: uint,
    condition-after:  uint,
    materials-used:   (string-ascii 128),
    performed-at:     uint,               ;; stacks-block-height
    notes:            (string-ascii 256)
  }
)

;; Per-artwork conservation index (artwork-id + local-index -> conservation-id)
(define-map artwork-conservation
  { artwork-id: uint, index: uint }
  { conservation-id: uint }
)

;; Appraisals keyed by artwork-id + sequential index
(define-map appraisals
  { artwork-id: uint, index: uint }
  {
    appraiser:    principal,
    value-ustx:   uint,
    appraised-at: uint,
    notes:        (string-ascii 256)
  }
)

;; Per-artwork appraisal count
(define-map appraisal-count
  { artwork-id: uint }
  { count: uint }
)

;; Authenticity certificates issued by registrars
(define-map authenticity-certs
  { artwork-id: uint }
  {
    issued-by: principal,
    issued-at: uint,
    cert-hash: (buff 32),   ;; hash of the off-chain certificate document
    notes:     (string-ascii 256)
  }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (has-role (who principal) (role uint))
  (default-to false
    (get active (map-get? roles { principal: who, role: role }))
  )
)

(define-private (is-registrar (who principal))
  (or (is-eq who CONTRACT-OWNER) (has-role who ROLE-REGISTRAR))
)

(define-private (is-conservator (who principal))
  (or (is-eq who CONTRACT-OWNER) (has-role who ROLE-CONSERVATOR))
)

(define-private (is-appraiser (who principal))
  (or (is-eq who CONTRACT-OWNER) (has-role who ROLE-APPRAISER))
)

(define-private (artwork-exists (artwork-id uint))
  (is-some (map-get? artworks { artwork-id: artwork-id }))
)

(define-private (valid-condition (c uint))
  (and (>= c u1) (<= c u5))
)

(define-private (valid-status (s uint))
  (or (is-eq s STATUS-ACTIVE)
      (is-eq s STATUS-STOLEN)
      (is-eq s STATUS-LOST)
      (is-eq s STATUS-DESTROYED))
)

;; ============================================================
;; ROLE MANAGEMENT (contract owner only)
;; ============================================================

;; Grant a role to a principal
(define-public (grant-role (who principal) (role uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq role ROLE-REGISTRAR)
                  (is-eq role ROLE-CONSERVATOR)
                  (is-eq role ROLE-APPRAISER)) ERR-INVALID-PARAMS)
    (ok (map-set roles { principal: who, role: role } { active: true }))
  )
)

;; Revoke a role from a principal
(define-public (revoke-role (who principal) (role uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (ok (map-set roles { principal: who, role: role } { active: false }))
  )
)

;; ============================================================
;; ARTWORK REGISTRATION
;; ============================================================

;; Register a new artwork and establish the first ownership record.
;; Only registrars may call this function.
(define-public (register-artwork
    (title           (string-ascii 128))
    (artist          (string-ascii 64))
    (creation-year   uint)
    (medium          (string-ascii 64))
    (dimensions      (string-ascii 64))
    (edition         (string-ascii 32))
    (provenance-hash (buff 32))
    (initial-owner   principal)
    (condition       uint)
    (notes           (string-ascii 256))
  )
  (let
    (
      (artwork-id (var-get next-artwork-id))
    )
    (asserts! (is-registrar tx-sender)    ERR-NOT-REGISTRAR)
    (asserts! (> (len title) u0)          ERR-INVALID-PARAMS)
    (asserts! (> (len artist) u0)         ERR-INVALID-PARAMS)
    (asserts! (valid-condition condition)  ERR-INVALID-PARAMS)

    ;; Store core artwork data
    (map-set artworks { artwork-id: artwork-id }
      {
        title:              title,
        artist:             artist,
        creation-year:      creation-year,
        medium:             medium,
        dimensions:         dimensions,
        edition:            edition,
        provenance-hash:    provenance-hash,
        current-owner:      initial-owner,
        status:             STATUS-ACTIVE,
        condition:          condition,
        registered-by:      tx-sender,
        registered-at:      stacks-block-height,
        last-updated-at:    stacks-block-height,
        owner-count:        u1,
        exhibition-count:   u0,
        conservation-count: u0
      }
    )

    ;; Record the first (genesis) ownership entry
    (map-set ownership-history { artwork-id: artwork-id, index: u0 }
      {
        owner:           initial-owner,
        acquired-at:     stacks-block-height,
        relinquished-at: u0,
        price-ustx:      u0,
        notes:           notes
      }
    )

    ;; Initialise appraisal counter
    (map-set appraisal-count { artwork-id: artwork-id } { count: u0 })

    ;; Advance global artwork counter
    (var-set next-artwork-id (+ artwork-id u1))
    (ok artwork-id)
  )
)

;; ============================================================
;; OWNERSHIP TRANSFER (two-step: initiate then accept)
;; ============================================================

;; Step 1 - current owner proposes a transfer to a new owner.
;; The offer sits in pending-transfers until the recipient accepts or it is cancelled.
(define-public (initiate-transfer
    (artwork-id uint)
    (to         principal)
    (price-ustx uint)
    (notes      (string-ascii 256))
  )
  (let
    (
      (art (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
    )
    (asserts! (is-eq (get current-owner art) tx-sender)    ERR-NOT-OWNER)
    (asserts! (is-eq (get status art) STATUS-ACTIVE)       ERR-ARTWORK-STOLEN)
    (asserts! (not (is-eq to tx-sender))                   ERR-SAME-OWNER)
    (asserts! (is-none (map-get? pending-transfers { artwork-id: artwork-id }))
              ERR-TRANSFER-PENDING)
    (asserts! (< (get owner-count art) MAX-OWNERS-HISTORY) ERR-MAX-REACHED)

    (map-set pending-transfers { artwork-id: artwork-id }
      {
        from:         tx-sender,
        to:           to,
        price-ustx:   price-ustx,
        notes:        notes,
        initiated-at: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Step 2 - the intended recipient accepts the transfer,
;; finalising the provenance chain.
(define-public (accept-transfer (artwork-id uint))
  (let
    (
      (art       (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
      (transfer  (unwrap! (map-get? pending-transfers { artwork-id: artwork-id }) ERR-NO-PENDING-TRANSFER))
      (old-index (- (get owner-count art) u1))
      (new-index (get owner-count art))
    )
    (asserts! (is-eq (get to transfer) tx-sender) ERR-NOT-AUTHORIZED)

    ;; Stamp the closing block on the outgoing owner's record
    (match (map-get? ownership-history { artwork-id: artwork-id, index: old-index })
      prev-record
        (map-set ownership-history { artwork-id: artwork-id, index: old-index }
          (merge prev-record { relinquished-at: stacks-block-height })
        )
      true
    )

    ;; Create the new ownership record
    (map-set ownership-history { artwork-id: artwork-id, index: new-index }
      {
        owner:           tx-sender,
        acquired-at:     stacks-block-height,
        relinquished-at: u0,
        price-ustx:      (get price-ustx transfer),
        notes:           (get notes transfer)
      }
    )

    ;; Update the artwork with the new owner and incremented count
    (map-set artworks { artwork-id: artwork-id }
      (merge art
        {
          current-owner:   tx-sender,
          last-updated-at: stacks-block-height,
          owner-count:     (+ new-index u1)
        }
      )
    )

    ;; Clear the pending transfer
    (map-delete pending-transfers { artwork-id: artwork-id })
    (ok true)
  )
)

;; Cancel a pending transfer; only the initiating owner may do this.
(define-public (cancel-transfer (artwork-id uint))
  (let
    (
      (transfer (unwrap! (map-get? pending-transfers { artwork-id: artwork-id }) ERR-NO-PENDING-TRANSFER))
    )
    (asserts! (is-eq (get from transfer) tx-sender) ERR-NOT-AUTHORIZED)
    (map-delete pending-transfers { artwork-id: artwork-id })
    (ok true)
  )
)

;; ============================================================
;; EXHIBITION MANAGEMENT
;; ============================================================

;; Record a new exhibition entry for an artwork.
;; end-block should be set later via close-exhibition.
(define-public (record-exhibition
    (artwork-id  uint)
    (venue       (string-ascii 128))
    (start-block uint)
    (notes       (string-ascii 256))
  )
  (let
    (
      (art           (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
      (exhibition-id (var-get next-exhibition-id))
      (local-index   (get exhibition-count art))
    )
    (asserts! (is-registrar tx-sender)                ERR-NOT-REGISTRAR)
    (asserts! (> (len venue) u0)                      ERR-INVALID-PARAMS)
    (asserts! (< local-index MAX-EXHIBITIONS-PER-ART) ERR-MAX-REACHED)

    (map-set exhibitions { exhibition-id: exhibition-id }
      {
        artwork-id:  artwork-id,
        venue:       venue,
        curator:     tx-sender,
        start-block: start-block,
        end-block:   u0,
        notes:       notes,
        recorded-by: tx-sender,
        recorded-at: stacks-block-height
      }
    )

    (map-set artwork-exhibitions { artwork-id: artwork-id, index: local-index }
      { exhibition-id: exhibition-id }
    )

    (map-set artworks { artwork-id: artwork-id }
      (merge art
        {
          exhibition-count: (+ local-index u1),
          last-updated-at:  stacks-block-height
        }
      )
    )

    (var-set next-exhibition-id (+ exhibition-id u1))
    (ok exhibition-id)
  )
)

;; Mark an exhibition as closed by setting its end-block.
(define-public (close-exhibition
    (exhibition-id uint)
    (end-block     uint)
  )
  (let
    (
      (exh (unwrap! (map-get? exhibitions { exhibition-id: exhibition-id }) ERR-EXHIBITION-NOT-FOUND))
    )
    (asserts! (is-registrar tx-sender)               ERR-NOT-REGISTRAR)
    (asserts! (is-eq (get end-block exh) u0)         ERR-EXHIBITION-CLOSED)
    (asserts! (>= end-block (get start-block exh))   ERR-INVALID-PARAMS)

    (map-set exhibitions { exhibition-id: exhibition-id }
      (merge exh { end-block: end-block })
    )
    (ok true)
  )
)

;; ============================================================
;; CONSERVATION RECORDS
;; ============================================================

;; Add a conservation / restoration record for an artwork.
;; Automatically updates the artwork's current condition grade.
(define-public (add-conservation-record
    (artwork-id       uint)
    (work-type        (string-ascii 64))
    (work-description (string-ascii 256))
    (condition-before uint)
    (condition-after  uint)
    (materials-used   (string-ascii 128))
    (notes            (string-ascii 256))
  )
  (let
    (
      (art             (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
      (conservation-id (var-get next-conservation-id))
      (local-index     (get conservation-count art))
    )
    (asserts! (is-conservator tx-sender)                   ERR-NOT-CONSERVATOR)
    (asserts! (> (len work-type) u0)                       ERR-INVALID-PARAMS)
    (asserts! (valid-condition condition-before)            ERR-INVALID-PARAMS)
    (asserts! (valid-condition condition-after)             ERR-INVALID-PARAMS)
    (asserts! (< local-index MAX-CONSERVATION-RECORDS)     ERR-MAX-REACHED)

    (map-set conservation-records { conservation-id: conservation-id }
      {
        artwork-id:       artwork-id,
        conservator:      tx-sender,
        work-type:        work-type,
        work-description: work-description,
        condition-before: condition-before,
        condition-after:  condition-after,
        materials-used:   materials-used,
        performed-at:     stacks-block-height,
        notes:            notes
      }
    )

    (map-set artwork-conservation { artwork-id: artwork-id, index: local-index }
      { conservation-id: conservation-id }
    )

    ;; Update artwork condition and conservation count
    (map-set artworks { artwork-id: artwork-id }
      (merge art
        {
          condition:          condition-after,
          conservation-count: (+ local-index u1),
          last-updated-at:    stacks-block-height
        }
      )
    )

    (var-set next-conservation-id (+ conservation-id u1))
    (ok conservation-id)
  )
)

;; ============================================================
;; APPRAISALS
;; ============================================================

;; Record a formal valuation by a licensed appraiser.
(define-public (add-appraisal
    (artwork-id uint)
    (value-ustx uint)
    (notes      (string-ascii 256))
  )
  (let
    (
      (art   (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
      (ac    (default-to { count: u0 } (map-get? appraisal-count { artwork-id: artwork-id })))
      (index (get count ac))
    )
    (asserts! (is-appraiser tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> value-ustx u0)        ERR-INVALID-PARAMS)

    (map-set appraisals { artwork-id: artwork-id, index: index }
      {
        appraiser:    tx-sender,
        value-ustx:   value-ustx,
        appraised-at: stacks-block-height,
        notes:        notes
      }
    )

    (map-set appraisal-count { artwork-id: artwork-id } { count: (+ index u1) })
    (map-set artworks { artwork-id: artwork-id }
      (merge art { last-updated-at: stacks-block-height })
    )
    (ok index)
  )
)

;; ============================================================
;; AUTHENTICITY CERTIFICATE
;; ============================================================

;; Issue or update an on-chain authenticity certificate for an artwork.
;; The cert-hash should be the SHA-256 of the signed certificate document.
(define-public (issue-authenticity-cert
    (artwork-id uint)
    (cert-hash  (buff 32))
    (notes      (string-ascii 256))
  )
  (let
    (
      (art (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
    )
    (asserts! (is-registrar tx-sender) ERR-NOT-REGISTRAR)

    (map-set authenticity-certs { artwork-id: artwork-id }
      {
        issued-by: tx-sender,
        issued-at: stacks-block-height,
        cert-hash: cert-hash,
        notes:     notes
      }
    )
    (map-set artworks { artwork-id: artwork-id }
      (merge art { last-updated-at: stacks-block-height })
    )
    (ok true)
  )
)

;; ============================================================
;; STATUS AND METADATA UPDATES
;; ============================================================

;; Update the status of an artwork (e.g. mark as stolen, lost, or destroyed).
(define-public (update-artwork-status
    (artwork-id uint)
    (new-status uint)
    (notes      (string-ascii 256))
  )
  (let
    (
      (art (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
    )
    (asserts! (is-registrar tx-sender)  ERR-NOT-REGISTRAR)
    (asserts! (valid-status new-status) ERR-INVALID-PARAMS)

    (map-set artworks { artwork-id: artwork-id }
      (merge art
        {
          status:          new-status,
          last-updated-at: stacks-block-height
        }
      )
    )
    (ok true)
  )
)

;; Update the off-chain provenance document hash for an artwork.
(define-public (update-provenance-hash
    (artwork-id      uint)
    (provenance-hash (buff 32))
  )
  (let
    (
      (art (unwrap! (map-get? artworks { artwork-id: artwork-id }) ERR-ARTWORK-NOT-FOUND))
    )
    (asserts! (is-registrar tx-sender) ERR-NOT-REGISTRAR)

    (map-set artworks { artwork-id: artwork-id }
      (merge art
        {
          provenance-hash: provenance-hash,
          last-updated-at: stacks-block-height
        }
      )
    )
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

;; Return the full artwork record.
(define-read-only (get-artwork (artwork-id uint))
  (map-get? artworks { artwork-id: artwork-id })
)

;; Return only the current owner of an artwork.
(define-read-only (get-current-owner (artwork-id uint))
  (match (map-get? artworks { artwork-id: artwork-id })
    art (some (get current-owner art))
    none
  )
)

;; Return a specific entry in the ownership lineage.
(define-read-only (get-ownership-record (artwork-id uint) (index uint))
  (map-get? ownership-history { artwork-id: artwork-id, index: index })
)

;; Return the pending transfer for an artwork (if any).
(define-read-only (get-pending-transfer (artwork-id uint))
  (map-get? pending-transfers { artwork-id: artwork-id })
)

;; Return a global exhibition record by its exhibition-id.
(define-read-only (get-exhibition (exhibition-id uint))
  (map-get? exhibitions { exhibition-id: exhibition-id })
)

;; Return the Nth exhibition record associated with an artwork.
(define-read-only (get-artwork-exhibition (artwork-id uint) (index uint))
  (match (map-get? artwork-exhibitions { artwork-id: artwork-id, index: index })
    entry (map-get? exhibitions { exhibition-id: (get exhibition-id entry) })
    none
  )
)

;; Return a global conservation record by its conservation-id.
(define-read-only (get-conservation-record (conservation-id uint))
  (map-get? conservation-records { conservation-id: conservation-id })
)

;; Return the Nth conservation record associated with an artwork.
(define-read-only (get-artwork-conservation-record (artwork-id uint) (index uint))
  (match (map-get? artwork-conservation { artwork-id: artwork-id, index: index })
    entry (map-get? conservation-records { conservation-id: (get conservation-id entry) })
    none
  )
)

;; Return a specific appraisal record.
(define-read-only (get-appraisal (artwork-id uint) (index uint))
  (map-get? appraisals { artwork-id: artwork-id, index: index })
)

;; Return the total number of appraisal records for an artwork.
(define-read-only (get-appraisal-count (artwork-id uint))
  (default-to u0 (get count (map-get? appraisal-count { artwork-id: artwork-id })))
)

;; Return the authenticity certificate for an artwork.
(define-read-only (get-authenticity-cert (artwork-id uint))
  (map-get? authenticity-certs { artwork-id: artwork-id })
)

;; Return a compact summary of an artwork's provenance metrics.
(define-read-only (get-artwork-summary (artwork-id uint))
  (match (map-get? artworks { artwork-id: artwork-id })
    art
      (some {
        artwork-id:         artwork-id,
        title:              (get title art),
        artist:             (get artist art),
        creation-year:      (get creation-year art),
        current-owner:      (get current-owner art),
        status:             (get status art),
        condition:          (get condition art),
        owner-count:        (get owner-count art),
        exhibition-count:   (get exhibition-count art),
        conservation-count: (get conservation-count art),
        has-cert:           (is-some (map-get? authenticity-certs { artwork-id: artwork-id }))
      })
    none
  )
)

;; Check whether a principal holds a given role.
(define-read-only (has-role-check (who principal) (role uint))
  (has-role who role)
)

;; Check whether a principal is a registrar.
(define-read-only (is-registrar-check (who principal))
  (is-registrar who)
)

;; Check whether a principal is a conservator.
(define-read-only (is-conservator-check (who principal))
  (is-conservator who)
)

;; Check whether a principal is an appraiser.
(define-read-only (is-appraiser-check (who principal))
  (is-appraiser who)
)

;; Return the next artwork ID that will be assigned.
(define-read-only (get-next-artwork-id)
  (var-get next-artwork-id)
)

;; Return the next exhibition ID that will be assigned.
(define-read-only (get-next-exhibition-id)
  (var-get next-exhibition-id)
)

;; Return the next conservation ID that will be assigned.
(define-read-only (get-next-conservation-id)
  (var-get next-conservation-id)
)
