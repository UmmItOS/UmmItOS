------------------------- MODULE DisplaysModel -------------------------

EXTENDS Naturals

CONSTANTS
    ChildSurvives,
    Seconds,
    MaxApplies

VARIABLES
    shellAlive, open,
    snap,
    snapLayout,
    remaining,
    running,
    queued,
    layout,
    seen,
    fileExists,
    fileContent,
    age,
    wd,
    applies, crashes,
    fails,
    kept

vars == <<shellAlive, open, snap, snapLayout, remaining, running, queued, layout, seen,
          fileExists, fileContent, age, wd, applies, crashes, fails, kept>>

Min(a, b) == IF a < b THEN a ELSE b
Max(a, b) == IF a > b THEN a ELSE b
Effect(c) == IF c = "revorig" THEN "orig" ELSE "chg"
Layouts == {"orig", "chg"}
Cmds == {"none", "apply", "revorig", "revchg"}

Init ==
    /\ shellAlive = TRUE /\ open = FALSE
    /\ snap = FALSE /\ snapLayout = "orig" /\ remaining = 0
    /\ running = "none" /\ queued = "none"
    /\ layout = "orig" /\ seen = "orig"
    /\ fileExists = FALSE /\ fileContent = "orig" /\ age = 0 /\ wd = {}
    /\ applies = 0 /\ crashes = 0 /\ fails = 0 /\ kept = FALSE

Run(c) ==
    IF running = "none" THEN running' = c /\ queued' = queued
    ELSE queued' = c /\ running' = running

Revert ==
    IF snap
    THEN /\ snap' = FALSE
         /\ Run(IF snapLayout = "orig" THEN "revorig" ELSE "revchg")
         /\ UNCHANGED fileExists
    ELSE UNCHANGED <<snap, fileExists, running, queued>>

Open ==
    /\ shellAlive /\ ~open
    /\ open' = TRUE /\ seen' = layout
    /\ UNCHANGED <<fails, shellAlive, snap, snapLayout, remaining, running, queued, layout,
                   fileExists, fileContent, age, wd, applies, crashes, kept>>

Close ==
    /\ shellAlive /\ open
    /\ open' = FALSE /\ Revert
    /\ UNCHANGED <<fails, shellAlive, snapLayout, remaining, layout, seen, fileContent, age, wd,
                   applies, crashes, kept>>

Apply ==
    /\ shellAlive /\ open /\ ~kept /\ applies < MaxApplies
    /\ running = "none" /\ queued = "none"
    /\ snap' = TRUE
    /\ snapLayout' = IF snap THEN snapLayout ELSE seen
    /\ fileContent' = IF snap THEN snapLayout ELSE seen
    /\ remaining' = Seconds /\ fileExists' = TRUE /\ age' = 0
    /\ wd' = wd \cup {Seconds}
    /\ applies' = applies + 1
    /\ Run("apply")
    /\ UNCHANGED <<fails, shellAlive, open, layout, seen, crashes, kept>>

Keep ==
    /\ shellAlive /\ snap
    /\ snap' = FALSE /\ fileExists' = FALSE /\ kept' = TRUE /\ open' = FALSE
    /\ UNCHANGED <<fails, shellAlive, snapLayout, remaining, running, queued, layout, seen,
                   fileContent, age, wd, applies, crashes>>

RunnerDone ==
    /\ shellAlive /\ running # "none"
    /\ layout' = IF running = "apply" THEN "chg" ELSE Effect(running)
    /\ seen' = IF running = "apply" THEN "chg" ELSE Effect(running)
    /\ running' = queued /\ queued' = "none"
    /\ fileExists' = IF queued = "none" /\ ~snap THEN FALSE ELSE fileExists
    /\ UNCHANGED <<fails, shellAlive, open, snap, snapLayout, remaining, fileContent,
                   age, wd, applies, crashes, kept>>

RunnerFail ==
    /\ shellAlive /\ running # "none" /\ fails < 1
    /\ fails' = fails + 1 /\ seen' = layout
    /\ running' = queued /\ queued' = "none"
    /\ IF queued = "none" /\ running # "apply"
       THEN /\ snap' = TRUE /\ remaining' = Seconds /\ wd' = wd \cup {Seconds}
            /\ snapLayout' = Effect(running) /\ UNCHANGED fileExists
       ELSE /\ fileExists' = IF queued = "none" /\ ~snap THEN FALSE ELSE fileExists
            /\ UNCHANGED <<snap, remaining, wd, snapLayout>>
    /\ UNCHANGED <<shellAlive, open, layout, fileContent, age, applies, crashes, kept>>

Tick ==
    /\ running = "none"
    /\ age' = Min(age + 1, Seconds)
    /\ wd' = {Max(e - 1, 0) : e \in wd}
    /\ IF shellAlive /\ snap
       THEN /\ remaining' = remaining - 1
            /\ IF remaining - 1 <= 0
               THEN Revert
               ELSE UNCHANGED <<snap, fileExists, running, queued>>
       ELSE UNCHANGED <<remaining, snap, fileExists, running, queued>>
    /\ UNCHANGED <<fails, shellAlive, open, snapLayout, layout, seen, fileContent, applies, crashes, kept>>

WatchdogFire ==
    /\ 0 \in wd /\ wd' = wd \ {0}
    /\ IF fileExists /\ age >= Seconds
       THEN layout' = fileContent /\ fileExists' = FALSE
       ELSE UNCHANGED <<layout, fileExists>>
    /\ UNCHANGED <<fails, shellAlive, open, snap, snapLayout, remaining, running, queued, seen,
                   fileContent, age, applies, crashes, kept>>

Crash ==
    /\ shellAlive /\ crashes < 1
    /\ shellAlive' = FALSE /\ open' = FALSE /\ snap' = FALSE /\ remaining' = 0
    /\ queued' = "none" /\ running' = "none"
    /\ layout' = IF ChildSurvives /\ running # "none"
                 THEN (IF running = "apply" THEN "chg" ELSE Effect(running))
                 ELSE layout
    /\ crashes' = crashes + 1
    /\ UNCHANGED <<fails, snapLayout, seen, fileExists, fileContent, age, wd, applies, kept>>

Restart ==
    /\ ~shellAlive /\ shellAlive' = TRUE
    /\ IF fileExists
       THEN layout' = fileContent /\ fileExists' = FALSE /\ seen' = fileContent
       ELSE UNCHANGED <<layout, fileExists>> /\ seen' = layout
    /\ UNCHANGED <<fails, open, snap, snapLayout, remaining, running, queued, fileContent, age, wd,
                   applies, crashes, kept>>

Next == Open \/ Close \/ Apply \/ Keep \/ RunnerDone \/ RunnerFail \/ Tick \/ WatchdogFire \/ Crash \/ Restart

Spec == Init /\ [][Next]_vars

TypeOK ==
    /\ shellAlive \in BOOLEAN /\ open \in BOOLEAN /\ snap \in BOOLEAN
    /\ snapLayout \in Layouts /\ remaining \in 0..Seconds
    /\ running \in Cmds /\ queued \in Cmds
    /\ layout \in Layouts /\ seen \in Layouts
    /\ fileExists \in BOOLEAN /\ fileContent \in Layouts /\ age \in 0..Seconds
    /\ wd \subseteq 0..Seconds /\ applies \in 0..MaxApplies /\ crashes \in 0..1 /\ fails \in 0..1 /\ kept \in BOOLEAN

Pending == ~kept /\ (layout = "chg" \/ running = "apply" \/ queued = "apply")

Covered ==
    \/ snap /\ snapLayout = "orig"
    \/ fileExists /\ fileContent = "orig" /\ (wd # {} \/ ~shellAlive)
    \/ running = "revorig" \/ queued = "revorig"

NeverStranded == Pending => Covered

SnapshotIsHome == (snap => snapLayout = "orig") /\ (fileExists => fileContent = "orig")

=============================================================================
