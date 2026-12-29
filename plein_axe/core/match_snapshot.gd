class_name MatchSnapshot
extends RefCounted
## Photo legere d'un instant : c'est la SEULE chose que l'affichage lit pour dessiner.
## Le direct et les ralentis utilisent donc le meme code.

const PF := 14  ## nombres par joueur

var tick: int = 0
var clock: float = 0.0
var phase: int = 0
var ball_pos: Vector3
var ball_rot: Quaternion
var ball_vel: Vector3
var ball_owner: int = -1
var ball_held: bool = false
## Par joueur : x, y, z, vx, vz, facing, move, move_time, move_len, move_contact, dir_x, dir_y, dir_z, flags
## flags : 1 = pied gauche, 2 = sur le terrain, 4 = sprint, 8 = protege ; puis variant * 16 ; puis skill * 1024
var p: PackedFloat32Array = PackedFloat32Array()


static func capture(s: MatchState) -> MatchSnapshot:
	var r := MatchSnapshot.new()
	r.tick = s.tick
	r.clock = s.clock
	r.phase = s.phase
	r.ball_pos = s.ball.pos
	r.ball_rot = s.ball.rot.get_rotation_quaternion()
	r.ball_vel = s.ball.vel
	r.ball_owner = s.ball.owner
	r.ball_held = s.ball.held
	r.p.resize(s.players.size() * PF)
	var o := 0
	for q in s.players:
		var fl := (1 if q.move_left else 0) | (2 if q.on_pitch else 0) | (4 if q.cmd.sprint else 0) \
			| (8 if q.cmd.shield else 0) | (q.variant * 16) | (int(q.skill) * 1024)
		r.p[o] = q.pos.x
		r.p[o + 1] = q.pos.y
		r.p[o + 2] = q.pos.z
		r.p[o + 3] = q.vel.x
		r.p[o + 4] = q.vel.z
		r.p[o + 5] = q.facing
		r.p[o + 6] = q.move
		r.p[o + 7] = q.move_time
		r.p[o + 8] = q.move_len
		r.p[o + 9] = q.move_contact
		r.p[o + 10] = q.move_dir.x
		r.p[o + 11] = q.move_dir.y
		r.p[o + 12] = q.move_dir.z
		r.p[o + 13] = fl
		o += PF
	return r


func player_pos(i: int) -> Vector3:
	var o := i * PF
	return Vector3(p[o], p[o + 1], p[o + 2])


func flags(i: int) -> int:
	return int(p[i * PF + 13])
