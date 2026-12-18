---------------------------- MODULE LockModel ----------------------------

CONSTANT AllowPreview

VARIABLES
    locked,
    previewing,
    preparing,
    then,
    grab,
    unlocking,
    releaseTimer,
    checking,
    subLocked,
    authed,
    wantLock

vars == <<locked, previewing, preparing, then, grab, unlocking, releaseTimer,
          checking, subLocked, authed, wantLock>>

Init ==
    /\ locked = FALSE /\ previewing = FALSE /\ preparing = FALSE
    /\ then = "none" /\ grab = "idle"
    /\ unlocking = FALSE /\ releaseTimer = FALSE /\ checking = FALSE
    /\ subLocked = FALSE /\ authed = FALSE /\ wantLock = FALSE

StartCapture(t) ==
    /\ preparing' = TRUE /\ grab' = "running" /\ then' = t

Lock ==
    /\ IF locked /\ unlocking
         THEN
              /\ releaseTimer' = FALSE /\ unlocking' = FALSE /\ authed' = FALSE /\ wantLock' = FALSE
              /\ UNCHANGED <<locked, previewing, preparing, then, grab, checking, subLocked>>
         ELSE IF locked
           THEN UNCHANGED vars
         ELSE IF preparing
           THEN
                /\ then' = "lock" /\ wantLock' = TRUE
                /\ UNCHANGED <<locked, previewing, preparing, grab, unlocking, releaseTimer, checking, subLocked, authed>>
           ELSE /\ StartCapture("lock")
                /\ wantLock' = TRUE
                /\ UNCHANGED <<locked, previewing, unlocking, releaseTimer, checking, subLocked, authed>>

Preview ==
    AllowPreview /\
    IF previewing
      THEN /\ previewing' = FALSE
           /\ UNCHANGED <<locked, preparing, then, grab, unlocking, releaseTimer, checking, subLocked, authed, wantLock>>
      ELSE IF ~preparing
        THEN /\ StartCapture("preview")
             /\ UNCHANGED <<locked, previewing, unlocking, releaseTimer, checking, subLocked, authed, wantLock>>
        ELSE UNCHANGED vars

Release2Body ==
    /\ preparing' = FALSE /\ grab' = "idle" /\ then' = "none"
    /\ locked' = (locked \/ then = "lock")
    /\ previewing' = (previewing \/ then = "preview")
    /\ authed' = IF then = "lock" THEN FALSE ELSE authed
    /\ wantLock' = IF then = "lock" THEN FALSE ELSE wantLock
    /\ releaseTimer' = IF then = "lock" THEN FALSE ELSE releaseTimer
    /\ unlocking' = IF then = "lock" THEN FALSE ELSE unlocking

GrabFail ==
    /\ grab = "running"
    /\ Release2Body
    /\ UNCHANGED <<checking, subLocked>>

GrabOk ==
    /\ grab = "running"
    /\ grab' = "loaded"
    /\ UNCHANGED <<locked, previewing, preparing, then, unlocking, releaseTimer, checking, subLocked, authed, wantLock>>

Ready ==
    /\ grab = "loaded"
    /\ Release2Body
    /\ UNCHANGED <<checking, subLocked>>

Submit ==
    /\ (locked \/ previewing) /\ ~checking
    /\ checking' = TRUE /\ subLocked' = locked
    /\ UNCHANGED <<locked, previewing, preparing, then, grab, unlocking, releaseTimer, authed, wantLock>>

PamFail ==
    /\ checking
    /\ checking' = FALSE
    /\ UNCHANGED <<locked, previewing, preparing, then, grab, unlocking, releaseTimer, subLocked, authed, wantLock>>

PamSuccess ==
    /\ checking
    /\ checking' = FALSE
    /\ IF subLocked = locked
         THEN /\ unlocking' = TRUE /\ releaseTimer' = TRUE
              /\ authed' = (authed \/ (subLocked /\ locked))
         ELSE UNCHANGED <<unlocking, releaseTimer, authed>>
    /\ UNCHANGED <<locked, previewing, preparing, then, grab, subLocked, wantLock>>

ReleaseFire ==
    /\ releaseTimer
    /\ locked' = FALSE /\ previewing' = FALSE /\ unlocking' = FALSE /\ releaseTimer' = FALSE
    /\ UNCHANGED <<preparing, then, grab, checking, subLocked, authed, wantLock>>

User   == Lock \/ Preview \/ Submit
System == GrabFail \/ GrabOk \/ Ready \/ PamFail \/ PamSuccess \/ ReleaseFire

Next == User \/ System

Spec == Init /\ [][Next]_vars
             /\ WF_vars(GrabOk \/ GrabFail) /\ WF_vars(Ready)
             /\ WF_vars(PamFail \/ PamSuccess) /\ WF_vars(ReleaseFire)

TypeOK ==
    /\ then \in {"none", "lock", "preview"}
    /\ grab \in {"idle", "running", "loaded"}
    /\ preparing = (grab # "idle")

NoUnauthenticatedUnlock == [][locked /\ ~locked' => authed]_vars

NoUnlockWhileLockPending == [][~(wantLock /\ locked /\ ~locked')]_vars

LockRequestHonoured == wantLock ~> ~wantLock

=============================================================================
