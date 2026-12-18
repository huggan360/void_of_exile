class_name InteractionTarget
extends Node3D
## Attach to any NPC, prop or landmark. UI handles proximity; game code handles activation.
signal activated(player: Node3D)
signal confirmed(player: Node3D)
## One of `options` was chosen (its index).
signal chosen(player: Node3D, index: int)
@export var title := "Interact"
@export_multiline var description := "Would you like to interact?"
@export var portrait: Texture2D
@export var action_text := "Talk"
@export_multiline var response := "Welcome!"
@export_range(1, 8) var reach := 3.5
@export var enabled := true
## A second action offered once the card is open (e.g. "Use key"); "" hides it.
var extra_text := ""
## Optional final-page confirmation. Opening a conversation never confirms it.
var confirm_text := ""
var cancel_text := "No"
## Devices may receive an authoritative result while their card is open.
var live_response := false
## A target that places itself next to the player in available() (a fence,
## a landed ship's hull, the pilot's landing offer): the card always asks it,
## wherever it was last.
var follows_player := false
## The key the card shows (and the action that answers it).
var key_action := "interact"
## Optional 1-10 dungeon rating.
var difficulty := -1.0
## Acts on the key press and closes the card at once (no response page).
var instant := false
## While near, the large card at the bottom (shops, tales, gates, travel).
## Otherwise a small prompt beside the player and a dot on the target
## (InteractionPrompt): benches, chairs, taps, everyday folk.
var large := false
## Held down rather than pressed (HoldPress): actions that are easy to
## regret, like going out of the ship.
var hold := false
## Several actions on the small prompt, picked with the mouse wheel and
## answered by choose(): [{text = "Sit", hold = false}].
var options: Array = []
## options[0] on a tap of the key and options[1] once it is held (a house
## construction: tap to use it, hold to pick it up). Both lines show at once.
var tap_hold := false

func _ready() -> void:
	add_to_group("interaction_targets")

func available(player: Node3D) -> bool:
	if not enabled or not is_instance_valid(player) or not is_inside_tree(): return false
	if get_parent() is TownNPC and (get_parent() as TownNPC).scared: return false
	return global_position.distance_to(player.global_position) <= reach

func activate(player: Node3D) -> bool:
	if not available(player): return false
	activated.emit(player)
	return not instant

## The large card: asked for, rated, asking a yes or no, or part of a tale.
func is_large() -> bool:
	if large or difficulty>=0.0 or confirm_text!="": return true
	var near: Array[Node] = get_children()
	if get_parent(): near.append_array(get_parent().get_children())
	return near.any(func(node: Node) -> bool: return node is QuestMarker)

## Where the prompt's dot sits: chest height for folk and for targets left
## on the ground, where they are for ones already placed higher.
func marker_position() -> Vector3:
	return global_position + Vector3.UP*(1.2 if position.y < 0.5 else 0.0)

## Whether the key must be held for this action (or for option `index`).
func holds(index := 0) -> bool:
	if options.is_empty(): return hold
	return bool((options[clampi(index, 0, options.size()-1)] as Dictionary).get("hold", hold))

## Called before the card shows its texts, so a target can describe the moment.
func refresh(_player: Node3D) -> void:
	pass

## What the camera turns to while the card is open.
func focus() -> Node3D:
	return get_parent() as Node3D if get_parent() is Node3D else self

## The second action was chosen.
func extra(_player: Node3D) -> void:
	pass


## Option `index` was chosen on the prompt. True keeps the card open to read `response`.
func choose(player: Node3D, index: int) -> bool:
	if not available(player): return false
	chosen.emit(player, index)
	return false


func confirm(player: Node3D) -> bool:
	if not available(player): return false
	confirmed.emit(player)
	return true
