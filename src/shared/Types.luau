--!strict
-- Sdílené datové typy pro FireTrainer v2

export type RoleId = "VZ" | "S" | "H1" | "H2" | "H3" | "H4"

export type ScenarioId = "Car" | "Garage" | "House" | "Incident" | "Trafo" | "GasPipe" | "Factory" | "Crash"
export type CarDriveType = "ICE" | "LPG" | "EV"

export type NozzlePattern = "Compact" | "Fog" | "Shield"
export type FuelClass = "Solid" | "Liquid" | "GasLeak" | "BatteryHV"

export type SocketKind = "B_Out" | "B_In" | "C_Out" | "C_In"

export type HoseType = "B" | "C"

export type HoseRecord = {
	Id: string,
	HoseType: HoseType,
	StartSocketId: string,
	EndSocketId: string?, -- nil pokud je hadice nesena nebo položena volně
	CarrierUserId: number?,
	ControlPoints: { Vector3 },
	Sections: number, -- počet spojených hadic, každá má 20 m
	Joints: { number }, -- vzdálenosti spojek mezi hadicemi od začátku (studs po trase)
	MaxLength: number, -- studs
	CurrentLength: number, -- studs, natažená část
	Pressure: number,
	Flow: number,
	Burst: boolean,
	Adapter: boolean, -- na konci hadice B je přechod B-C
	Reversed: boolean, -- rozvinutá od vstupu B; po připojení druhého konce se obrátí po směru vody
}

export type SocketState = {
	SocketId: string,
	SocketKind: SocketKind,
	ParentEquipmentId: string,
	ValveOpen: boolean,
	ConnectedHoseId: string,
	NextHoseId: string?, -- hadice C vedoucí dál z přechodu na konci hadice B
	HasNozzle: boolean,
	WorldPosition: Vector3,
}

export type InstructorSeverity = "Info" | "Warning" | "Danger"

export type InstructorRuleDef = {
	Id: string,
	MlCode: string,
	Message: string,
	Severity: InstructorSeverity,
	CooldownSec: number,
}

return {}
