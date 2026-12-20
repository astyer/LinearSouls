class_name Golem

extends CharacterBody2D

var golem_rock_scene = preload("res://scenes/golem_rock.tscn")

const SPEED = 300.0
const JUMP_VELOCITY = -400.0

# Get the gravity from the project settings to be synced with RigidBody nodes.
var gravity: int = ProjectSettings.get_setting("physics/2d/default_gravity") * 2

var directionFacing: int = -1
var isOnFloor: bool = false
var isLandingJump: bool = false

var directionToPlayer: int
var distanceToPlayer: float

const STUNNED_REQUIREMENT = 80
const STUN_REDUCTION = 10
var stunnedProgress: int = 0

func _ready():
	SignalBus.hit_boss.connect(_on_hit_boss)
	Globals.parryTimer.connect("timeout", on_parry_timer_timeout)
	$AP.play('Wakeup')
	
func _physics_process(delta: float) -> void:
	if !isOnFloor:
		velocity.y += gravity * delta 
		
	var players = get_tree().get_nodes_in_group("players")
	if players.size() == 0:
		return
	var player: Player = players[0]
	
	var new_x_velocity: float = move_toward(velocity.x, 0, 40)
	
	directionToPlayer = signf(position.direction_to(player.position).x)
	distanceToPlayer = position.distance_to(player.position)

	match $AP.assigned_animation:
		'Idle':
			face_player()
			if($AttackCooldownTimer.is_stopped()):
				if true:
					$AP.play('Idle')
				else:
					if(distanceToPlayer <= 250):
						$AP.play(Helpers.rand_option({'Stomp': 70, 'JumpStart': 10, 'RockPickup': 20}))
					elif(distanceToPlayer <= 800):
						$AP.play(Helpers.rand_option({'JumpStart': 30, 'RockPickup': 70}))
					else:
						$AP.play('RockPickup')
		'Jump':
			if(isOnFloor):
				if isLandingJump:
					$AttackCooldownTimer.start(1.5)
					isLandingJump = false
				$GolemSprite/JumpArea2D/JumpHitbox.disabled = true
				new_x_velocity = move_toward(velocity.x, 0, 20)
				#@todo get up animation
				if ($AttackCooldownTimer.is_stopped()):
					$AP.play('Idle')
			else:
				new_x_velocity = move_toward(velocity.x, 0, 10)
		'RockHold':
			face_player()
			if($AttackCooldownTimer.is_stopped()):
				if(distanceToPlayer <= 250):
					$AP.play('RockSlam')
				elif(distanceToPlayer <= 350):
					$AP.play(Helpers.rand_option({'RockSlam': 90, 'RockThrow': 20}))
				elif(distanceToPlayer <= 500):
					$AP.play(Helpers.rand_option({'RockSlam': 40, 'RockThrow': 60}))
				else:
					$AP.play('RockThrow')
			
	velocity.x = new_x_velocity
	
	var collision = move_and_collide(velocity * delta)
	if collision:
		if(collision.get_collider().name.contains('Wall')):
			velocity = velocity.slide(collision.get_normal())
		if(collision.get_collider().name == 'Floor'):
			velocity = velocity.slide(collision.get_normal())
			isOnFloor = true

func _on_animation_finished(anim_name: StringName) -> void:
	match anim_name:
		'Wakeup':
			$AP.play('Idle')
			#$AP.play('Wakeup')
		'Stomp':
			#@todo play slowdown animation and slow down over time
			$AP.play('Idle')
			$AttackCooldownTimer.start(1.5)
		'JumpStart':
			$AP.play('Jump')
			velocity.y = -1400
			velocity.x = directionToPlayer * distanceToPlayer * 2
			isOnFloor = false
		'Jump':
			isLandingJump = true
		'RockPickup':
			$AP.play('RockHold')
			$AttackCooldownTimer.start(0.5)
		'RockSlam':
			$AP.play('RockHold')
			$AttackCooldownTimer.start(0.5)
		'RockThrow':
			$AP.play('Idle')
			$AttackCooldownTimer.start(2)
		'Parried':
			handle_stun_progress(40)
			if $AP.current_animation != 'Stunned':
				$AP.play('Idle')
			$AttackCooldownTimer.start(0.5)
		'Stunned':
			$AP.play('Idle')
			$AttackCooldownTimer.start(0.5)
			
func face_player() -> void:
	if(directionFacing != directionToPlayer):
		#@todo turnaround animation				
		directionFacing = directionToPlayer
		scale.x *= -1

func handle_golem_stomp_move() -> void:
	velocity.x = directionFacing * 500
	
func throw_rock() -> void:
	var rock = golem_rock_scene.instantiate()
	add_child(rock)
	
func hit_player(damage: int, hitVelocity: int, requireOnFloor: bool = false) -> void:
	print("hit p")
	if !$AttackCooldownTimer.is_stopped(): # check the attack wasn't already canceled from parry
		return
	$HitPlayerTimer.start()
	SignalBus.hit_player.emit(damage, hitVelocity, requireOnFloor)
	
func handle_stun_progress(stunProgress: int):
	if $AP.current_animation == 'Stunned':
		return
	stunnedProgress += stunProgress
	if stunnedProgress >= STUNNED_REQUIREMENT:
		call_deferred('reset_state')
		$AP.play('Stunned')
		stunnedProgress = 0
	
func on_parried(cooldown: int, hitVelocity: int) -> void:
	$AttackCooldownTimer.start(cooldown)
	stop_all_AP_audio()
	z_index = -1
	SignalBus.hit_parry.emit()
	call_deferred('on_parried_deferred', hitVelocity)
	
func on_parried_deferred(hitVelocity: int) -> void:
	reset_state()
	velocity.x = hitVelocity
	process_mode = Node.PROCESS_MODE_DISABLED
	
func on_parry_timer_timeout() -> void:
	process_mode = Node.PROCESS_MODE_INHERIT
	z_index = 0
	$AP.play('Parried')

func _on_stomp_area_2d_body_entered(_body: Node2D) -> void:
	call_deferred('hit_player', 25, 800 * directionFacing)
func _on_jump_area_2d_body_entered(_body: Node2D) -> void:
	hit_player(60, 1200 * directionToPlayer, true)
func _on_rock_up_area_2d_body_entered(_body: Node2D) -> void:
	call_deferred('hit_player', 15, 600 * directionFacing)
func _on_rock_slam_area_2d_body_entered(_body: Node2D) -> void:
	call_deferred('hit_player', 20, 400 * directionFacing)
	
func _on_stomp_area_2d_area_entered(area: Area2D) -> void:
	on_parried(1.5, 400 * -directionFacing)
func _on_rock_up_area_2d_area_entered(area: Area2D) -> void: # maybe make not parryable
	on_parried(1, 200 * -directionFacing)
func _on_rock_slam_area_2d_area_entered(area: Area2D) -> void:
	on_parried(2, 200 * -directionFacing)
	
func _on_hit_boss(damage: int, hitVelocity: int, stunProgress: int) -> void:
	if !$HitPlayerTimer.is_stopped(): # prevent player from hitting boss in same moment they were hit
		return
	SignalBus.boss_damaged.emit(damage)
	if !$AP.current_animation == 'Stunned':
		velocity.x = hitVelocity
	handle_stun_progress(stunProgress)
	var dmg_tween = get_tree().create_tween()
	dmg_tween.tween_method(func(value): $GolemSprite.material.set_shader_parameter("amplifier", value), .5, 0, .15);
	
func stop_all_AP_audio():
	for child in $AP.get_children():
		if child is AudioStreamPlayer2D:
			child.stop()
			
func _on_stunned_progress_timer_timeout() -> void:
	if stunnedProgress >= STUN_REDUCTION:
		stunnedProgress -= STUN_REDUCTION
	
# having this use all RESET animation track values is tricky (and probably unnecessary) so can update this as needed
func reset_state():
	$GolemSprite/StompArea2D/StompHitbox.disabled = true
	$GolemSprite/RockUpArea2D/RockUpHitbox.disabled = true
	$GolemSprite/RockSlamArea2D/RockSlamHitbox.disabled = true
