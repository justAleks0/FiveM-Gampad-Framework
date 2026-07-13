-- gp-taxi config. Shared between client and server.

Config = {}

Config.CabModel      = 'taxi'                -- vehicle spawned as the cab
Config.DriverModel   = 'a_m_m_business_01'   -- the driver ped (any valid ped)

Config.SpawnDistance = 60.0   -- cab spawns roughly this far away, on a road
Config.ArriveDist    = 12.0   -- cab is "here" once this close to you (pickup)
Config.DropoffDist   = 20.0   -- ride is "arrived" once this close to the waypoint
Config.DriveSpeed    = 25.0   -- m/s the cab drives (~55 mph)
Config.PickupTimeout = 90     -- seconds the cab waits for you before leaving

-- Fare = Base + PerMeter × straight-line distance (pickup → destination),
-- capped at Max. The server clamps to Max so a client can't overcharge itself.
Config.FareBase      = 10
Config.FarePerMeter  = 0.03
Config.FareMax       = 2000
