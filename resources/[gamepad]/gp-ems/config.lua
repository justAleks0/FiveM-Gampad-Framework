EmsConfig = {}

-- Models for the response
EmsConfig.AmbulanceModel = `ambulance`
EmsConfig.MedicModel     = `s_m_m_paramedic_01`

-- Seconds the player lies bleeding on the ground before the ambulance is
-- dispatched (the ragdoll/blood moment plays out here).
EmsConfig.BleedOutSeconds = 3

-- Before taking over on death, wait for the death ragdoll to finish, so a crash
-- that yeets you through the windscreen flings the body naturally instead of
-- freezing it mid-air and re-dropping. We wait until the body is on the ground
-- and still for SettleQuietMs, up to a hard cap of SettleMaxMs.
EmsConfig.SettleQuietMs = 450
EmsConfig.SettleMaxMs   = 8000

-- AI driving. Urgent but RESPONSIBLE: it stays on the road network and steers
-- around cars/peds/objects (won't plough through anyone), but it runs red lights
-- and won't sit queued in traffic. It does NOT take terrain shortcuts, mount
-- kerbs or drive the wrong way -- those are what sent it climbing guardrails and
-- off-road. The siren is on and traffic ahead is nudged aside (ClearPathRadius).
EmsConfig.DriveSpeed = 18.0
EmsConfig.DriveStyle = 786748

-- How close (metres) the ambulance must get to count as "arrived"
EmsConfig.ArriveRadius = 18.0

-- The ambulance is NEVER force-loaded on a timer -- it takes as long as it needs
-- to reach you, and if it stops making progress it re-routes itself
-- (StallRetaskMs) rather than giving up. These only bound the LATER legs so a
-- truly broken AI can't strand you dead on the ground forever.
EmsConfig.MedicApproachTimeout   = 45000   -- generous: medics may have a long walk to reach you
EmsConfig.DriveToHospitalTimeout = 90000
EmsConfig.StallRetaskMs          = 6000

-- A car can't reach everywhere. If the ambulance can't get any nearer to you
-- for this long (dead-end, off-road, up stairs...), it parks as close as the
-- roads allow and the crew finish the last stretch ON FOOT to carry you back.
EmsConfig.OnFootAfterMs = 14000
-- ...BUT only hand off to a foot approach when the truck is genuinely CLOSE. If
-- it's still farther than this, a stall means it's stuck in traffic / hunting an
-- off-ramp -- NOT parked as close as it can get -- so it keeps re-routing instead
-- of dumping the crew to hike a whole block. This is what stops the medics
-- starting their walk from way off by the freeway.
EmsConfig.OnFootMaxDist = 40.0
-- Absolute last-resort: if the truck can't even get within OnFootMaxDist for this
-- long (a truly unreachable spot), give up and walk from wherever it stopped, so
-- an impossible route still can't strand you forever.
EmsConfig.FarStuckMs    = 60000

-- Only the car(s) directly in the ambulance's nose, within this many metres,
-- get eased aside. Keep this SMALL — a wide radius shoves the whole road into a
-- pile-up around the truck instead of clearing a lane.
EmsConfig.ClearPathRadius = 14.0

-- Recovery in the bed
EmsConfig.RecoverSeconds = 12
EmsConfig.ReviveHealth   = 200

-- Hospital bed prop laid down at the `hospital_bed` point so this works without
-- a custom interior. Set to false to lay the player on the bare point instead.
EmsConfig.BedProp       = `v_med_cbbed`
EmsConfig.BedPropZDrop  = 1.0     -- prop is created this far below the point, then dropped to the ground
EmsConfig.BedLieHeight  = 0.55    -- how far above the bed surface the body lies
EmsConfig.WakeSideOffset = 1.0    -- on getting up, stand this many metres to the bed's RIGHT (beside it, not on it)

-- Lying-on-back animation, used on the ambulance stretcher AND in the recovery
-- bed. This morgue-table clip is the standard "laid out flat" pose and loads
-- reliably; the switch-scene sleeping clips often won't stream (you end up
-- standing).
EmsConfig.PatientAnim = { dict = 'anim@gangops@morgue@table@', clip = 'ko_front' }

-- Where the patient lies in the BACK of the ambulance, relative to the truck
-- (x = right, y = forward/back so negative points at the rear bay, z = up).
-- Tune these if the body clips into the floor/wall or pokes out.
EmsConfig.AmbulanceBayOffset = { x = 0.0, y = -0.75, z = 0.35 }
EmsConfig.AmbulanceBayRot    = { x = 0.0, y = 0.0, z = 90.0 }

-- Medic CARRY (shown on screen, no fades). The limp player is attached in front
-- of the medic and both play a carry animation while the medic walks. The
-- offset/rotation are fiddly — tune if the patient floats, sinks, or clips into
-- the medic. y = in front of the medic, z = up, CarryRot.z spins the body.
EmsConfig.CarryMedicAnim  = { dict = 'anim@heists@box_carry@',        clip = 'idle' }
EmsConfig.CarryPlayerAnim = { dict = 'anim@gangops@morgue@table@',    clip = 'ko_front' }
EmsConfig.CarryOffset     = { x = 0.0, y = 0.42, z = 0.50 }
EmsConfig.CarryRot        = { x = 0.0, y = 0.0, z = 90.0 }
EmsConfig.CarryWalkSpeed  = 1.2     -- 1.0 walk, 2.0 run

-- Fallback locations used until the admin places the real ones in-game
-- (Admin menu -> Points Editor). Defaults sit around Pillbox Hill Medical.
EmsConfig.Defaults = {
    ems_station   = { x = 294.6, y = -574.0, z = 43.2, h = 70.0 },
    hospital_park = { x = 294.6, y = -580.0, z = 43.2, h = 70.0 },
    hospital_bed  = { x = 330.1, y = -595.5, z = 43.3, h = 60.0 },
}
