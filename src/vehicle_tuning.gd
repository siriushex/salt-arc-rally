class_name RallyTuning
extends Resource

@export_group("Chassis")
@export var model_name: String = "Salt Arc Rally"
@export var electric: bool = false
@export var flight_capable: bool = false
@export var wheelbase: float = 2.51
@export var track_width: float = 1.76
@export var body_size: Vector3 = Vector3(1.81, 0.58, 3.91)
@export var roof_size: Vector3 = Vector3(1.46, 0.37, 1.59)
@export var roof_center: Vector3 = Vector3(0, 0.49, 0.12)
@export var front_drive_share: float = 0.38
@export var mass_kg: float = 1120.0
@export var wheel_radius: float = 0.355
@export var suspension_rest: float = 0.475
@export var suspension_travel: float = 0.14
@export var spring_rate: float = 28000.0
@export var damper_rate: float = 3900.0

@export_group("Power and braking")
@export var engine_force: float = 8150.0
@export var boost_force: float = 3900.0
@export var brake_force: float = 10800.0
@export var top_speed: float = 26.6
@export var boost_speed: float = 34.0
@export var reverse_speed: float = 7.5
@export var hop_speed: float = 4.1

@export_group("Tyres")
@export var sand_grip: float = 0.78
@export var wet_sand_grip: float = 0.90
@export var water_grip: float = 0.39
@export var asphalt_grip: float = 0.87
@export var rear_grip: float = 0.88
@export var handbrake_grip: float = 0.18
@export var steering_low_speed: float = 34.0
@export var steering_high_speed: float = 15.0


@export_group("Loose surfaces")
@export var grass_grip := 0.62
@export var dirt_grip := 0.72
@export var mud_grip := 0.445
@export var corn_grip := 0.48
@export var sand_resistance := 0.041
@export var sand_depth := 0.045
@export var mud_resistance := 0.133
@export var field_resistance := 0.163
@export var spin_response := 1.0
@export var compaction_gain := 0.38
@export var tyre_relaxation := 0.15
@export var brake_bias := 0.58
@export var steering_geometry := 0.76
@export var rebound_ratio := 1.13
@export var anti_roll := 4200.0
@export var air_drag := 0.64
@export var yaw_assist := 1.0
@export var com_y := -0.10
@export var steering_rate := 3.7
@export var boost_drain := 0.31
@export var recharge := 0.16
@export var flight_duration := 12.0
@export var flight_acceleration := 10.4
@export var flight_limit := 11.0
@export var flight_rate := 4.4


func ride_height() -> float:
	return suspension_rest + wheel_radius - 0.045 - mass_kg * 9.81 / (4.0 * spring_rate)
