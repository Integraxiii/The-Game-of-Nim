extends Control

# Math Society Strategy Games v2
# Normal-play Matchstick Nim + a duck counting strategy game.
# Counting is permanently fixed to +1, +2, or +3 ducks per turn.

const TABLE := Color("#eaf4ff")
const PAPER := Color("#ffffff")
const PAPER_2 := Color("#e9f1ff")
const INK := Color("#173152")
const MUTED := Color("#526780")
const RED := Color("#2364cf")
const RED_DARK := Color("#194ca4")
const GREEN := Color("#16816a")
const BLUE := Color("#367cc9")
const GREEN_LIGHT := Color("#16816a")
const LOSE_RED := Color("#c34353")
const COMPUTER_MATCH_DELAY := 0.36
const COMPUTER_DUCK_DELAY := 0.22
const FIXED_NIM_PILES: Array[int] = [3, 5, 7]
const COUNT_CHOICES := 3
const PLAYER_ONE_COLOR := Color("#c33c45")
const PLAYER_TWO_COLOR := Color("#2364cf")
const PLAYER_ONE_TINT := Color("#fff0f1")
const PLAYER_TWO_TINT := Color("#eaf3ff")

enum GameMode { NONE, NIM, COUNTING }
enum Phase { WAITING, PLAYER, COMPUTER, GAME_OVER }

class MatchstickButton:
    extends Button
    var row_index := 0

    func _init() -> void:
        flat = true
        custom_minimum_size = Vector2(42, 88)
        focus_mode = Control.FOCUS_NONE
        mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
        add_theme_stylebox_override("focus", StyleBoxEmpty.new())

    func _draw() -> void:
        var cx := size.x * 0.5
        var opacity := 1.0 if not disabled else 0.34
        var shaft_top := 19.0
        var shaft_height := maxf(30.0, size.y - 24.0)
        draw_rect(Rect2(cx - 2.0, shaft_top + 2.0, 6.0, shaft_height), Color(0.16, 0.10, 0.06, 0.14 * opacity), true)
        draw_rect(Rect2(cx - 3.0, shaft_top, 6.0, shaft_height), Color(0.94, 0.64, 0.24, opacity), true)
        draw_rect(Rect2(cx - 1.2, shaft_top, 2.4, shaft_height), Color(1.0, 0.84, 0.46, opacity), true)
        draw_circle(Vector2(cx, 13.0), 7.0, Color(0.78, 0.22, 0.27, opacity))
        draw_circle(Vector2(cx - 0.8, 12.2), 5.3, Color(0.98, 0.36, 0.40, opacity))
        if not disabled and is_hovered():
            draw_arc(Vector2(cx, 13.0), 10.0, 0.0, TAU, 24, Color(0.55, 0.19, 0.16, 0.75), 2.0)

    func set_turn_enabled(value: bool) -> void:
        disabled = not value
        mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if value else Control.CURSOR_ARROW
        queue_redraw()

class DuckToken:
    extends Control
    var owner_id := 1
    var duck_number := 1

    func _init(number_value: int = 1, owner_value: int = 1) -> void:
        duck_number = number_value
        owner_id = owner_value
        custom_minimum_size = Vector2(48, 42)
        mouse_filter = Control.MOUSE_FILTER_IGNORE

        var number_label := Label.new()
        number_label.text = str(duck_number)
        number_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
        number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        number_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
        number_label.add_theme_font_size_override("font_size", 9)
        number_label.add_theme_color_override("font_color", Color("#574c41"))
        number_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(number_label)

    func _draw() -> void:
        var body := Color("#f5ca45")
        var body_dark := Color("#dea92f")
        var beak := Color("#ef842d")
        var accent := Color("#c33c45") if owner_id == 1 else Color("#2364cf")

        draw_circle(Vector2(21, 21), 11.5, body)
        draw_circle(Vector2(31, 12), 8.2, body)
        draw_colored_polygon(PackedVector2Array([
            Vector2(38, 12), Vector2(46, 15), Vector2(38, 17)
        ]), beak)
        draw_circle(Vector2(33, 10), 1.5, Color("#27211e"))
        draw_arc(Vector2(18, 20), 6.0, -0.8, 1.8, 14, body_dark, 2.0)
        draw_line(Vector2(25, 18), Vector2(31, 18), accent, 2.8)
        draw_line(Vector2(17, 31), Vector2(14, 35), body_dark, 1.5)
        draw_line(Vector2(24, 31), Vector2(27, 35), body_dark, 1.5)

var rng := RandomNumberGenerator.new()
var screen_host: Control
var game_mode: GameMode = GameMode.NONE
var phase: Phase = Phase.WAITING
var game_serial := 0

# Shared opponent state. Player 1 = You/P1, Player 2 = Computer/P2.
var versus_computer := true
var current_player := 1
var first_player := 1

# Setup controls
var nim_opponent_select: OptionButton
var nim_arrangement_select: OptionButton
var nim_first_select: OptionButton
var count_opponent_select: OptionButton
var count_target_select: OptionButton
var count_custom_target: SpinBox
var count_first_select: OptionButton

# Nim state
var nim_random_setup := false
var piles: Array[int] = FIXED_NIM_PILES.duplicate()
var turn_start_piles: Array[int] = []
var selected_row := -1
var removed_this_turn := 0
var nim_rows_box: VBoxContainer
var nim_status_label: Label
var nim_turn_panel: PanelContainer
var nim_substatus_label: Label
var nim_remaining_label: Label
var nim_setup_label: Label
var nim_message_label: Label
var nim_action_button: Button
var nim_undo_button: Button

# Counting state
var count_target := 21
var count_current := 0
var count_turns: Array[Dictionary] = []
var duck_owners: Array[int] = []
var count_status_label: Label
var count_turn_panel: PanelContainer
var count_substatus_label: Label
var count_total_label: Label
var count_progress_label: Label
var count_last_move_label: Label
var count_history_label: Label
var duck_grid: GridContainer
var count_choice_buttons: Array[Button] = []
var count_message_label: Label

# Overlays
var ready_overlay: Control
var result_overlay: Control

# Audio
var effect_player: AudioStreamPlayer
var result_sound_player: AudioStreamPlayer
var click_sound: AudioStreamWAV
var win_sound: AudioStreamWAV
var lose_sound: AudioStreamWAV

func _ready() -> void:
    rng.randomize()
    _build_base()
    _build_audio()
    _show_main_menu()

func _build_base() -> void:
    var bg := ColorRect.new()
    bg.color = TABLE
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(bg)

    screen_host = Control.new()
    screen_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(screen_host)

func _build_audio() -> void:
    effect_player = AudioStreamPlayer.new()
    effect_player.volume_db = -6.0
    add_child(effect_player)

    result_sound_player = AudioStreamPlayer.new()
    result_sound_player.volume_db = -2.0
    add_child(result_sound_player)

    click_sound = _make_tone_sequence([2200.0, 3350.0], 0.024, 0.22)
    win_sound = _make_tone_sequence([523.25, 659.25, 783.99, 1046.50], 0.12, 0.32)
    lose_sound = _make_tone_sequence([392.0, 311.13, 246.94, 196.0], 0.15, 0.30)

func _make_tone_sequence(frequencies: Array, note_length: float, volume: float) -> AudioStreamWAV:
    var sample_rate := 22050
    var samples_per_note := maxi(1, int(float(sample_rate) * note_length))
    var total_samples := samples_per_note * frequencies.size()
    var bytes := PackedByteArray()
    bytes.resize(total_samples * 2)

    for note_index in range(frequencies.size()):
        var frequency := float(frequencies[note_index])
        for sample_index in range(samples_per_note):
            var t := float(sample_index) / float(sample_rate)
            var progress := float(sample_index) / float(maxi(1, samples_per_note - 1))
            var envelope := sin(PI * progress)
            var sample := sin(TAU * frequency * t) * envelope * volume
            var pcm_value := int(clampf(sample, -1.0, 1.0) * 32767.0)
            var byte_offset := (note_index * samples_per_note + sample_index) * 2
            bytes.encode_s16(byte_offset, pcm_value)

    var stream := AudioStreamWAV.new()
    stream.format = AudioStreamWAV.FORMAT_16_BITS
    stream.mix_rate = sample_rate
    stream.stereo = false
    stream.data = bytes
    return stream

func _play_click_sound() -> void:
    effect_player.stream = click_sound
    effect_player.pitch_scale = rng.randf_range(0.93, 1.07)
    effect_player.play()

func _play_result_sound(human_win: bool) -> void:
    result_sound_player.stream = win_sound if human_win else lose_sound
    result_sound_player.pitch_scale = 1.0
    result_sound_player.play()

# -----------------------------------------------------------------------------
# Main menu and setup
# -----------------------------------------------------------------------------

func _show_main_menu() -> void:
    game_serial += 1
    game_mode = GameMode.NONE
    phase = Phase.WAITING
    _clear_screen()

    var outer := MarginContainer.new()
    outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    outer.add_theme_constant_override("margin_left", 24)
    outer.add_theme_constant_override("margin_right", 24)
    outer.add_theme_constant_override("margin_top", 42)
    outer.add_theme_constant_override("margin_bottom", 42)
    screen_host.add_child(outer)

    var main := VBoxContainer.new()
    main.alignment = BoxContainer.ALIGNMENT_CENTER
    main.add_theme_constant_override("separation", 18)
    outer.add_child(main)

    var eyebrow := Label.new()
    eyebrow.text = "MATH SOCIETY"
    eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    eyebrow.add_theme_color_override("font_color", Color("#526780"))
    eyebrow.add_theme_font_size_override("font_size", 20)
    main.add_child(eyebrow)

    var title := Label.new()
    title.text = "STRATEGY GAMES"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_color_override("font_color", INK)
    title.add_theme_font_size_override("font_size", 36)
    main.add_child(title)

    var subtitle := Label.new()
    subtitle.text = "Find the winning pattern."
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.add_theme_color_override("font_color", Color("#526780"))
    subtitle.add_theme_font_size_override("font_size", 19)
    main.add_child(subtitle)

    var cards := VBoxContainer.new()
    cards.alignment = BoxContainer.ALIGNMENT_CENTER
    cards.add_theme_constant_override("separation", 24)
    cards.custom_minimum_size.y = 520
    main.add_child(cards)

    cards.add_child(_make_game_card(
        "MATCHSTICK NIM",
        "Remove one or more matches from ONE row.\nTake the final match to win.",
        "CHOOSE NIM",
        _show_nim_setup
    ))
    cards.add_child(_make_game_card(
        "COUNTING DUCKS",
        "Add 1, 2, or 3 ducks each turn.\nWatch the flock grow until someone reaches the target.",
        "CHOOSE COUNTING",
        _show_count_setup
    ))

func _make_game_card(title_text: String, body_text: String, button_text: String, callback: Callable) -> PanelContainer:
    var card := PanelContainer.new()
    card.custom_minimum_size = Vector2(0, 245)
    card.add_theme_stylebox_override("panel", _style(PAPER, 16, 2, Color("#cadcf1")))

    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", 30)
    margin.add_theme_constant_override("margin_right", 30)
    margin.add_theme_constant_override("margin_top", 26)
    margin.add_theme_constant_override("margin_bottom", 26)
    card.add_child(margin)

    var box := VBoxContainer.new()
    box.alignment = BoxContainer.ALIGNMENT_CENTER
    box.add_theme_constant_override("separation", 18)
    margin.add_child(box)

    var title := Label.new()
    title.text = title_text
    title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_color_override("font_color", INK)
    title.add_theme_font_size_override("font_size", 28)
    box.add_child(title)

    var body := Label.new()
    body.text = body_text
    body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    body.size_flags_vertical = Control.SIZE_EXPAND_FILL
    body.add_theme_color_override("font_color", MUTED)
    body.add_theme_font_size_override("font_size", 19)
    box.add_child(body)

    var choose := _make_button(button_text, true)
    choose.custom_minimum_size = Vector2(250, 48)
    choose.pressed.connect(callback)
    box.add_child(choose)
    return card

func _show_nim_setup() -> void:
    game_serial += 1
    game_mode = GameMode.NIM
    phase = Phase.WAITING
    var body := _build_setup_shell("MATCHSTICK NIM", "Choose the opponent and starting arrangement.", _show_main_menu)

    nim_opponent_select = _add_option_row(body, "OPPONENT", ["Player vs Player", "Player vs Computer"], 1)
    nim_opponent_select.item_selected.connect(_on_nim_opponent_changed)
    nim_arrangement_select = _add_option_row(body, "ARRANGEMENT", ["3 - 5 - 7", "Random (3 piles, 1-7 each)"], 0)
    nim_first_select = _add_option_row(body, "FIRST TURN", ["You", "Computer"], 0)

    var rule_note := Label.new()
    rule_note.text = "Remove one or more matches from exactly ONE row. The player who takes the final match wins."
    rule_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    rule_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    rule_note.add_theme_color_override("font_color", MUTED)
    rule_note.add_theme_font_size_override("font_size", 18)
    body.add_child(rule_note)

    var play := _make_button("PLAY NIM", true)
    play.custom_minimum_size = Vector2(260, 48)
    play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    play.pressed.connect(_accept_nim_setup)
    body.add_child(play)

func _on_nim_opponent_changed(_index: int) -> void:
    _refresh_first_turn_options(nim_opponent_select, nim_first_select)

func _accept_nim_setup() -> void:
    versus_computer = nim_opponent_select.selected == 1
    nim_random_setup = nim_arrangement_select.selected == 1
    first_player = nim_first_select.selected + 1
    _prepare_nim_round()

func _show_count_setup() -> void:
    game_serial += 1
    game_mode = GameMode.COUNTING
    phase = Phase.WAITING
    var body := _build_setup_shell("COUNTING DUCKS", "Choose the opponent and target. Duck choices are always fixed at +1, +2, or +3.", _show_main_menu)

    count_opponent_select = _add_option_row(body, "OPPONENT", ["Player vs Player", "Player vs Computer"], 1)
    count_opponent_select.item_selected.connect(_on_count_opponent_changed)
    count_target_select = _add_option_row(body, "TARGET", ["21", "31", "Custom"], 0)

    var custom_row := VBoxContainer.new()
    custom_row.alignment = BoxContainer.ALIGNMENT_CENTER
    custom_row.add_theme_constant_override("separation", 14)
    body.add_child(custom_row)
    var custom_label := Label.new()
    custom_label.text = "CUSTOM TARGET"
    custom_label.custom_minimum_size.x = 180
    custom_label.add_theme_color_override("font_color", MUTED)
    custom_label.add_theme_font_size_override("font_size", 16)
    custom_row.add_child(custom_label)
    count_custom_target = SpinBox.new()
    count_custom_target.get_line_edit().add_theme_color_override("font_color", INK)
    count_custom_target.get_line_edit().add_theme_stylebox_override("normal", _style(PAPER_2, 8, 1, Color("#cadcf1")))
    count_custom_target.min_value = 5
    count_custom_target.max_value = 99
    count_custom_target.step = 1
    count_custom_target.value = 21
    count_custom_target.custom_minimum_size = Vector2(0, 46)
    custom_row.add_child(count_custom_target)
    var custom_hint := Label.new()
    custom_hint.text = "Used only when Target = Custom"
    custom_hint.add_theme_color_override("font_color", MUTED)
    custom_hint.add_theme_font_size_override("font_size", 15)
    custom_row.add_child(custom_hint)
    custom_hint.hide()

    var fixed_row := VBoxContainer.new()
    fixed_row.alignment = BoxContainer.ALIGNMENT_CENTER
    fixed_row.add_theme_constant_override("separation", 14)
    body.add_child(fixed_row)
    fixed_row.hide()
    var fixed_label := Label.new()
    fixed_label.text = "DUCKS PER TURN"
    fixed_label.custom_minimum_size.x = 180
    fixed_label.add_theme_color_override("font_color", MUTED)
    fixed_label.add_theme_font_size_override("font_size", 16)
    fixed_row.add_child(fixed_label)
    var fixed_value := Label.new()
    fixed_value.text = "+1, +2 or +3 ducks"
    fixed_value.custom_minimum_size = Vector2(0, 50)
    fixed_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    fixed_value.add_theme_color_override("font_color", INK)
    fixed_value.add_theme_font_size_override("font_size", 18)
    fixed_row.add_child(fixed_value)

    count_first_select = _add_option_row(body, "FIRST TURN", ["You", "Computer"], 0)

    var rule_note := Label.new()
    rule_note.text = "Each turn adds 1, 2, or 3 ducks. Ducks stay on the board, and the player who reaches the target wins."
    rule_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    rule_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    rule_note.add_theme_color_override("font_color", MUTED)
    rule_note.add_theme_font_size_override("font_size", 18)
    body.add_child(rule_note)

    var play := _make_button("PLAY COUNTING DUCKS", true)
    play.custom_minimum_size = Vector2(300, 48)
    play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    play.pressed.connect(_accept_count_setup)
    body.add_child(play)

func _on_count_opponent_changed(_index: int) -> void:
    _refresh_first_turn_options(count_opponent_select, count_first_select)

func _accept_count_setup() -> void:
    versus_computer = count_opponent_select.selected == 1
    first_player = count_first_select.selected + 1
    if count_target_select.selected == 0:
        count_target = 21
    elif count_target_select.selected == 1:
        count_target = 31
    else:
        count_target = int(count_custom_target.value)
    _prepare_count_round()

func _build_setup_shell(title_text: String, subtitle_text: String, back_callback: Callable) -> VBoxContainer:
    _clear_screen()
    var outer := MarginContainer.new()
    outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    outer.add_theme_constant_override("margin_left", 24)
    outer.add_theme_constant_override("margin_right", 24)
    outer.add_theme_constant_override("margin_top", 36)
    outer.add_theme_constant_override("margin_bottom", 36)
    screen_host.add_child(outer)

    var panel := PanelContainer.new()
    panel.add_theme_stylebox_override("panel", _style(PAPER, 16, 2, Color("#cadcf1")))
    outer.add_child(panel)

    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", 38)
    margin.add_theme_constant_override("margin_right", 38)
    margin.add_theme_constant_override("margin_top", 22)
    margin.add_theme_constant_override("margin_bottom", 22)
    panel.add_child(margin)

    var body := VBoxContainer.new()
    body.alignment = BoxContainer.ALIGNMENT_CENTER
    body.add_theme_constant_override("separation", 11)
    margin.add_child(body)

    var top := HBoxContainer.new()
    body.add_child(top)
    var back := _make_button("< MAIN MENU", false)
    back.custom_minimum_size = Vector2(135, 34)
    back.pressed.connect(back_callback)
    top.add_child(back)

    var title := Label.new()
    title.text = title_text
    title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_color_override("font_color", INK)
    title.add_theme_font_size_override("font_size", 32)
    body.add_child(title)

    var subtitle := Label.new()
    subtitle.text = subtitle_text
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    subtitle.add_theme_color_override("font_color", MUTED)
    subtitle.add_theme_font_size_override("font_size", 18)
    body.add_child(subtitle)
    body.add_child(HSeparator.new())
    return body

func _add_option_row(parent: VBoxContainer, label_text: String, items: Array, selected_index: int) -> OptionButton:
    var row := VBoxContainer.new()
    row.add_theme_constant_override("separation", 5)
    parent.add_child(row)

    var label := Label.new()
    label.text = label_text
    label.custom_minimum_size.x = 180
    label.add_theme_color_override("font_color", MUTED)
    label.add_theme_font_size_override("font_size", 16)
    row.add_child(label)

    var option := OptionButton.new()
    option.add_theme_color_override("font_color", INK)
    option.add_theme_color_override("font_hover_color", INK)
    option.add_theme_color_override("font_pressed_color", INK)
    option.add_theme_font_size_override("font_size", 20)
    option.add_theme_stylebox_override("normal", _style(PAPER_2, 9, 1, Color("#cadcf1")))
    option.add_theme_stylebox_override("hover", _style(PAPER_2, 9, 2, BLUE))
    option.add_theme_stylebox_override("pressed", _style(PAPER_2, 9, 2, BLUE))
    option.custom_minimum_size = Vector2(0, 50)
    for item in items:
        option.add_item(str(item))
    option.selected = selected_index
    row.add_child(option)
    return option

func _refresh_first_turn_options(opponent_select: OptionButton, first_select: OptionButton) -> void:
    if opponent_select == null or first_select == null:
        return
    first_select.clear()
    if opponent_select.selected == 1:
        first_select.add_item("You")
        first_select.add_item("Computer")
    else:
        first_select.add_item("Player 1")
        first_select.add_item("Player 2")
    first_select.selected = 0

# -----------------------------------------------------------------------------
# Matchstick Nim
# -----------------------------------------------------------------------------

func _prepare_nim_round() -> void:
    game_serial += 1
    game_mode = GameMode.NIM
    phase = Phase.WAITING
    current_player = first_player
    if nim_random_setup:
        piles = [rng.randi_range(1, 7), rng.randi_range(1, 7), rng.randi_range(1, 7)]
    else:
        piles = FIXED_NIM_PILES.duplicate()
    turn_start_piles = piles.duplicate()
    selected_row = -1
    removed_this_turn = 0
    _build_nim_game_screen()
    _show_ready_popup(
        "READY TO PLAY?",
        "Remove one or more matches from exactly ONE row during your turn.\nThe player who takes the FINAL match WINS.",
        _start_nim_after_ready
    )

func _build_nim_game_screen() -> void:
    _clear_screen()
    var main := _build_game_shell("MATCHSTICK NIM", ("Player vs Computer" if versus_computer else "Player vs Player") + "  -  " + ("Random setup" if nim_random_setup else "3 - 5 - 7") + "  -  Last match wins", _show_nim_setup)

    var board := PanelContainer.new()
    board.size_flags_vertical = Control.SIZE_EXPAND_FILL
    board.add_theme_stylebox_override("panel", _style(PAPER, 12, 2, Color("#cadcf1")))
    main.add_child(board)

    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", 14)
    margin.add_theme_constant_override("margin_right", 14)
    margin.add_theme_constant_override("margin_top", 10)
    margin.add_theme_constant_override("margin_bottom", 10)
    board.add_child(margin)

    var board_v := VBoxContainer.new()
    board_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
    board_v.add_theme_constant_override("separation", 2)
    margin.add_child(board_v)

    var top := VBoxContainer.new()
    top.custom_minimum_size.y = 40
    board_v.add_child(top)
    nim_turn_panel = PanelContainer.new()
    nim_turn_panel.custom_minimum_size.y = 88
    top.add_child(nim_turn_panel)
    var status_box := VBoxContainer.new()
    status_box.alignment = BoxContainer.ALIGNMENT_CENTER
    nim_turn_panel.add_child(status_box)
    nim_status_label = Label.new()
    nim_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    nim_status_label.add_theme_color_override("font_color", INK)
    nim_status_label.add_theme_font_size_override("font_size", 30 if not versus_computer else 23)
    status_box.add_child(nim_status_label)
    nim_substatus_label = Label.new()
    nim_substatus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    nim_substatus_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    nim_substatus_label.add_theme_color_override("font_color", MUTED)
    nim_substatus_label.add_theme_font_size_override("font_size", 15)
    status_box.add_child(nim_substatus_label)

    var info := HBoxContainer.new()
    info.alignment = BoxContainer.ALIGNMENT_CENTER
    info.add_theme_constant_override("separation", 14)
    top.add_child(info)
    nim_remaining_label = Label.new()
    nim_remaining_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    nim_remaining_label.add_theme_color_override("font_color", MUTED)
    nim_remaining_label.add_theme_font_size_override("font_size", 15)
    info.add_child(nim_remaining_label)
    nim_setup_label = Label.new()
    nim_setup_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    nim_setup_label.add_theme_color_override("font_color", INK)
    nim_setup_label.add_theme_font_size_override("font_size", 15)
    info.add_child(nim_setup_label)

    var rule := Label.new()
    rule.text = "One row per turn. Taking the LAST match WINS"
    rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    rule.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    rule.add_theme_color_override("font_color", MUTED)
    rule.add_theme_font_size_override("font_size", 15)
    board_v.add_child(rule)
    board_v.add_child(HSeparator.new())

    nim_rows_box = VBoxContainer.new()
    nim_rows_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
    nim_rows_box.alignment = BoxContainer.ALIGNMENT_CENTER
    nim_rows_box.add_theme_constant_override("separation", 14)
    board_v.add_child(nim_rows_box)
    board_v.add_child(HSeparator.new())

    nim_message_label = Label.new()
    nim_message_label.custom_minimum_size.y = 42
    nim_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    nim_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    nim_message_label.add_theme_color_override("font_color", INK)
    nim_message_label.add_theme_font_size_override("font_size", 15)
    board_v.add_child(nim_message_label)

    var actions := HBoxContainer.new()
    actions.alignment = BoxContainer.ALIGNMENT_CENTER
    actions.add_theme_constant_override("separation", 8)
    board_v.add_child(actions)
    nim_undo_button = _make_button("Undo", false)
    nim_undo_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    nim_undo_button.custom_minimum_size = Vector2(120, 60)
    nim_undo_button.pressed.connect(_undo_nim_turn)
    actions.add_child(nim_undo_button)
    nim_action_button = _make_button("End turn", true)
    nim_action_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    nim_action_button.custom_minimum_size = Vector2(180, 60)
    nim_action_button.pressed.connect(_end_nim_turn)
    actions.add_child(nim_action_button)

    _render_nim_rows()
    _update_nim_ui()

func _start_nim_after_ready() -> void:
    _hide_ready_popup()
    _begin_nim_turn()

func _begin_nim_turn() -> void:
    if game_mode != GameMode.NIM or phase == Phase.GAME_OVER:
        return
    selected_row = -1
    removed_this_turn = 0
    turn_start_piles = piles.duplicate()
    if _is_computer_turn():
        phase = Phase.COMPUTER
        _update_nim_ui()
        var serial := game_serial
        _computer_nim_turn(serial)
    else:
        phase = Phase.PLAYER
        _update_nim_ui()
        _render_nim_rows()

func _render_nim_rows() -> void:
    if nim_rows_box == null:
        return
    _clear_container(nim_rows_box)
    for row_index in range(piles.size()):
        var card := PanelContainer.new()
        card.custom_minimum_size.y = 126
        var active := selected_row == row_index and phase == Phase.PLAYER
        var row_accent := _player_color(current_player) if not versus_computer else BLUE
        var row_tint := _player_tint(current_player) if not versus_computer else Color("#e0f0ff")
        var idle_tint := Color("#f6f8fc") if not versus_computer else PAPER_2
        card.add_theme_stylebox_override("panel", _style(row_tint if active else idle_tint, 14, 3 if active else 2, row_accent if active else Color("#cadcf1")))
        nim_rows_box.add_child(card)
        var row := HBoxContainer.new()
        row.alignment = BoxContainer.ALIGNMENT_CENTER
        row.add_theme_constant_override("separation", 4)
        card.add_child(row)

        var row_label := Label.new()
        row_label.text = "R%d" % (row_index + 1)
        row_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        row_label.custom_minimum_size.x = 42
        row_label.add_theme_color_override("font_color", MUTED)
        row_label.add_theme_font_size_override("font_size", 18)
        row.add_child(row_label)

        var holder := HBoxContainer.new()
        holder.custom_minimum_size.x = 310
        holder.alignment = BoxContainer.ALIGNMENT_CENTER
        holder.add_theme_constant_override("separation", 2)
        row.add_child(holder)
        for _i in range(piles[row_index]):
            var match_button := MatchstickButton.new()
            match_button.row_index = row_index
            match_button.set_turn_enabled(phase == Phase.PLAYER and (selected_row == -1 or selected_row == row_index))
            match_button.pressed.connect(_on_nim_match_pressed.bind(row_index))
            holder.add_child(match_button)

        var count := Label.new()
        count.text = str(piles[row_index])
        count.custom_minimum_size.x = 36
        count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        count.add_theme_color_override("font_color", INK)
        count.add_theme_font_size_override("font_size", 16)
        row.add_child(count)

func _on_nim_match_pressed(row_index: int) -> void:
    if phase != Phase.PLAYER or game_mode != GameMode.NIM:
        return
    if row_index < 0 or row_index >= piles.size() or piles[row_index] <= 0:
        return
    if selected_row != -1 and selected_row != row_index:
        nim_message_label.text = "You already chose a row this turn. Finish or undo before changing rows."
        return
    selected_row = row_index
    piles[row_index] -= 1
    removed_this_turn += 1
    _play_click_sound()
    _render_nim_rows()
    _update_nim_ui()
    if _nim_total() == 0:
        _finish_round(current_player, _actor_name(current_player) + " took the final match.")

func _undo_nim_turn() -> void:
    if phase != Phase.PLAYER or removed_this_turn == 0:
        return
    piles = turn_start_piles.duplicate()
    selected_row = -1
    removed_this_turn = 0
    _render_nim_rows()
    _update_nim_ui()
    nim_message_label.text = "Turn restored. Choose any one row."

func _end_nim_turn() -> void:
    if phase != Phase.PLAYER or removed_this_turn <= 0 or _nim_total() == 0:
        return
    current_player = 3 - current_player
    _begin_nim_turn()

func _computer_nim_turn(serial: int) -> void:
    nim_message_label.text = "Computer is thinking..."
    await get_tree().create_timer(0.48).timeout
    if serial != game_serial or game_mode != GameMode.NIM or phase != Phase.COMPUTER:
        return
    var move := _best_nim_move()
    var row_index := move.x
    var amount := move.y
    nim_message_label.text = "Computer chose row %d." % (row_index + 1)
    for _i in range(amount):
        await get_tree().create_timer(COMPUTER_MATCH_DELAY).timeout
        if serial != game_serial or phase != Phase.COMPUTER:
            return
        piles[row_index] -= 1
        _play_click_sound()
        _render_nim_rows()
        _update_nim_ui()
    if _nim_total() == 0:
        _finish_round(2, "The computer took the final match.")
        return
    current_player = 1
    _begin_nim_turn()

func _best_nim_move() -> Vector2i:
    var nim_sum := 0
    for pile in piles:
        nim_sum = nim_sum ^ pile
    if nim_sum != 0:
        for row_index in range(piles.size()):
            var target := piles[row_index] ^ nim_sum
            if target < piles[row_index]:
                return Vector2i(row_index, piles[row_index] - target)
    var legal_rows: Array[int] = []
    for row_index in range(piles.size()):
        if piles[row_index] > 0:
            legal_rows.append(row_index)
    var chosen_row := legal_rows[rng.randi_range(0, legal_rows.size() - 1)]
    return Vector2i(chosen_row, rng.randi_range(1, piles[chosen_row]))

func _nim_total() -> int:
    var total := 0
    for pile in piles:
        total += pile
    return total

func _update_nim_ui() -> void:
    if nim_status_label == null:
        return
    nim_remaining_label.text = "%d matches remaining" % _nim_total()
    var parts: Array[String] = []
    for pile in piles:
        parts.append(str(pile))
    nim_setup_label.text = " / ".join(PackedStringArray(parts))

    if phase == Phase.WAITING:
        nim_status_label.text = "ROUND READY" if versus_computer else "PLAYER %d GOES FIRST" % current_player
        nim_substatus_label.text = "Press START ROUND in the popup."
        nim_message_label.text = "Board locked until the round starts."
    elif phase == Phase.COMPUTER:
        nim_status_label.text = "COMPUTER'S TURN"
        nim_substatus_label.text = "The computer is choosing."
    elif phase == Phase.PLAYER:
        nim_status_label.text = "YOUR TURN" if versus_computer else _actor_name(current_player).to_upper() + "'S TURN"
        if removed_this_turn == 0:
            nim_substatus_label.text = "Tap matches in one row."
            nim_message_label.text = "Remove at least one match."
        else:
            nim_substatus_label.text = "Keep picking row %d or end turn." % (selected_row + 1)
            nim_message_label.text = "%d removed this turn." % removed_this_turn

    _apply_turn_banner(nim_turn_panel, nim_status_label)
    if not versus_computer:
        _apply_player_button(nim_action_button, current_player)
    nim_action_button.disabled = phase != Phase.PLAYER or removed_this_turn == 0
    nim_undo_button.disabled = phase != Phase.PLAYER or removed_this_turn == 0

# -----------------------------------------------------------------------------
# Counting Ducks
# -----------------------------------------------------------------------------

func _prepare_count_round() -> void:
    game_serial += 1
    game_mode = GameMode.COUNTING
    phase = Phase.WAITING
    current_player = first_player
    count_current = 0
    count_turns.clear()
    duck_owners.clear()
    _build_count_game_screen()
    _show_ready_popup(
        "READY TO COUNT DUCKS?",
        "Each turn, choose +1, +2, or +3 ducks.\nThe ducks stay on the board and the flock keeps growing.\nWhoever places duck %d WINS." % count_target,
        _start_count_after_ready
    )

func _build_count_game_screen() -> void:
    _clear_screen()
    var main := _build_game_shell("COUNTING DUCKS", ("Player vs Computer" if versus_computer else "Player vs Player") + "  -  Target: %d  -  Choices always +1, +2, +3" % count_target, _show_count_setup)

    var board := PanelContainer.new()
    board.size_flags_vertical = Control.SIZE_EXPAND_FILL
    board.add_theme_stylebox_override("panel", _style(PAPER, 12, 2, Color("#cadcf1")))
    main.add_child(board)

    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", 18)
    margin.add_theme_constant_override("margin_right", 18)
    margin.add_theme_constant_override("margin_top", 10)
    margin.add_theme_constant_override("margin_bottom", 10)
    board.add_child(margin)

    var board_v := VBoxContainer.new()
    board_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
    board_v.add_theme_constant_override("separation", 5)
    margin.add_child(board_v)

    var top := VBoxContainer.new()
    top.custom_minimum_size.y = 44
    board_v.add_child(top)
    count_turn_panel = PanelContainer.new()
    count_turn_panel.custom_minimum_size.y = 88
    top.add_child(count_turn_panel)
    var status_box := VBoxContainer.new()
    status_box.alignment = BoxContainer.ALIGNMENT_CENTER
    count_turn_panel.add_child(status_box)
    count_status_label = Label.new()
    count_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    count_status_label.add_theme_color_override("font_color", INK)
    count_status_label.add_theme_font_size_override("font_size", 30 if not versus_computer else 23)
    status_box.add_child(count_status_label)
    count_substatus_label = Label.new()
    count_substatus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    count_substatus_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    count_substatus_label.add_theme_color_override("font_color", MUTED)
    count_substatus_label.add_theme_font_size_override("font_size", 15)
    status_box.add_child(count_substatus_label)
    count_progress_label = Label.new()
    count_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    count_progress_label.add_theme_color_override("font_color", MUTED)
    count_progress_label.add_theme_font_size_override("font_size", 18)
    top.add_child(count_progress_label)

    var center := VBoxContainer.new()
    center.size_flags_vertical = Control.SIZE_EXPAND_FILL
    center.add_theme_constant_override("separation", 10)
    board_v.add_child(center)

    var controls_panel := PanelContainer.new()
    controls_panel.custom_minimum_size = Vector2(0, 230)
    controls_panel.add_theme_stylebox_override("panel", _style(PAPER_2, 12, 1, Color("#cadcf1")))
    center.add_child(controls_panel)
    var controls_margin := MarginContainer.new()
    controls_margin.add_theme_constant_override("margin_left", 18)
    controls_margin.add_theme_constant_override("margin_right", 18)
    controls_margin.add_theme_constant_override("margin_top", 12)
    controls_margin.add_theme_constant_override("margin_bottom", 12)
    controls_panel.add_child(controls_margin)
    var controls_box := VBoxContainer.new()
    controls_box.alignment = BoxContainer.ALIGNMENT_CENTER
    controls_box.add_theme_constant_override("separation", 9)
    controls_margin.add_child(controls_box)

    var target_label := Label.new()
    target_label.text = "TARGET: %d DUCKS" % count_target
    target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    target_label.add_theme_color_override("font_color", MUTED)
    target_label.add_theme_font_size_override("font_size", 18)
    controls_box.add_child(target_label)

    count_total_label = Label.new()
    count_total_label.text = "0"
    count_total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    count_total_label.add_theme_color_override("font_color", RED_DARK)
    count_total_label.add_theme_font_size_override("font_size", 44)
    controls_box.add_child(count_total_label)

    var ducks_word := Label.new()
    ducks_word.text = "DUCKS ON THE BOARD"
    ducks_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    ducks_word.add_theme_color_override("font_color", MUTED)
    ducks_word.add_theme_font_size_override("font_size", 15)
    controls_box.add_child(ducks_word)

    var choose_hint := Label.new()
    choose_hint.text = "How many ducks will you add?"
    choose_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    choose_hint.add_theme_color_override("font_color", INK)
    choose_hint.add_theme_font_size_override("font_size", 18)
    controls_box.add_child(choose_hint)

    var choices := HBoxContainer.new()
    choices.alignment = BoxContainer.ALIGNMENT_CENTER
    choices.add_theme_constant_override("separation", 7)
    controls_box.add_child(choices)
    count_choice_buttons.clear()
    for amount in range(1, COUNT_CHOICES + 1):
        var choice := _make_button("+%d" % amount, true)
        choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        choice.custom_minimum_size = Vector2(82, 52)
        choice.pressed.connect(_on_count_choice.bind(amount))
        choices.add_child(choice)
        count_choice_buttons.append(choice)

    count_last_move_label = Label.new()
    count_last_move_label.text = "No ducks placed yet."
    count_last_move_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    count_last_move_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    count_last_move_label.add_theme_color_override("font_color", MUTED)
    count_last_move_label.add_theme_font_size_override("font_size", 16)
    controls_box.add_child(count_last_move_label)

    var history_title := Label.new()
    history_title.text = "RECENT TURNS"
    history_title.add_theme_color_override("font_color", INK)
    history_title.add_theme_font_size_override("font_size", 16)
    controls_box.add_child(history_title)
    history_title.hide()
    count_history_label = Label.new()
    count_history_label.text = "-"
    count_history_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    count_history_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    count_history_label.add_theme_color_override("font_color", MUTED)
    count_history_label.add_theme_font_size_override("font_size", 15)
    controls_box.add_child(count_history_label)
    count_history_label.hide()

    var flock_panel := PanelContainer.new()
    flock_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    flock_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
    flock_panel.custom_minimum_size = Vector2(0, 180)
    flock_panel.add_theme_stylebox_override("panel", _style(Color("#fff9e8"), 12, 1, Color("#cadcf1")))
    center.add_child(flock_panel)
    var flock_margin := MarginContainer.new()
    flock_margin.add_theme_constant_override("margin_left", 16)
    flock_margin.add_theme_constant_override("margin_right", 16)
    flock_margin.add_theme_constant_override("margin_top", 10)
    flock_margin.add_theme_constant_override("margin_bottom", 10)
    flock_panel.add_child(flock_margin)
    var flock_box := VBoxContainer.new()
    flock_box.add_theme_constant_override("separation", 5)
    flock_margin.add_child(flock_box)

    var flock_header := VBoxContainer.new()
    flock_box.add_child(flock_header)
    var flock_title := Label.new()
    flock_title.text = "THE GROWING FLOCK"
    flock_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    flock_title.add_theme_color_override("font_color", INK)
    flock_title.add_theme_font_size_override("font_size", 19)
    flock_header.add_child(flock_title)
    var legend := Label.new()
    legend.text = "Red: You     Blue: Computer" if versus_computer else "Red: Player 1     Blue: Player 2"
    legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    legend.add_theme_color_override("font_color", MUTED)
    legend.add_theme_font_size_override("font_size", 15)
    flock_header.add_child(legend)

    var scroll := ScrollContainer.new()
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    flock_box.add_child(scroll)
    duck_grid = GridContainer.new()
    duck_grid.columns = 7
    duck_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    duck_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
    duck_grid.add_theme_constant_override("h_separation", 8)
    duck_grid.add_theme_constant_override("v_separation", 2)
    scroll.add_child(duck_grid)

    count_message_label = Label.new()
    count_message_label.custom_minimum_size.y = 42
    count_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    count_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    count_message_label.add_theme_color_override("font_color", INK)
    count_message_label.add_theme_font_size_override("font_size", 16)
    board_v.add_child(count_message_label)

    _render_ducks()
    _update_count_ui()

func _start_count_after_ready() -> void:
    _hide_ready_popup()
    _begin_count_turn()

func _begin_count_turn() -> void:
    if game_mode != GameMode.COUNTING or phase == Phase.GAME_OVER:
        return
    if _is_computer_turn():
        phase = Phase.COMPUTER
        _update_count_ui()
        var serial := game_serial
        _computer_count_turn(serial)
    else:
        phase = Phase.PLAYER
        _update_count_ui()

func _on_count_choice(amount: int) -> void:
    if phase != Phase.PLAYER or game_mode != GameMode.COUNTING:
        return
    if amount < 1 or amount > COUNT_CHOICES:
        return
    amount = mini(amount, count_target - count_current)
    if amount <= 0:
        return
    _add_ducks_for_turn(current_player, amount)
    _play_click_sound()
    _render_ducks()
    _update_count_ui()
    if count_current == count_target:
        _finish_round(current_player, _actor_name(current_player) + " placed duck %d and reached the target." % count_target)
        return
    current_player = 3 - current_player
    _begin_count_turn()

func _computer_count_turn(serial: int) -> void:
    count_message_label.text = "Computer is choosing 1, 2, or 3 ducks..."
    await get_tree().create_timer(0.48).timeout
    if serial != game_serial or game_mode != GameMode.COUNTING or phase != Phase.COMPUTER:
        return

    var remaining := count_target - count_current
    var amount := mini(COUNT_CHOICES, remaining)
    if remaining > COUNT_CHOICES:
        var winning_amount := remaining % (COUNT_CHOICES + 1)
        if winning_amount == 0:
            amount = rng.randi_range(1, mini(COUNT_CHOICES, remaining))
        else:
            amount = winning_amount

    var start_number := count_current + 1
    for _i in range(amount):
        await get_tree().create_timer(COMPUTER_DUCK_DELAY).timeout
        if serial != game_serial or game_mode != GameMode.COUNTING or phase != Phase.COMPUTER:
            return
        count_current += 1
        duck_owners.append(2)
        _play_click_sound()
        _render_ducks()
        _update_count_ui()

    count_turns.append({
        "player": 2,
        "amount": amount,
        "start": start_number,
        "end": count_current
    })
    _update_count_ui()

    if count_current == count_target:
        _finish_round(2, "The computer placed duck %d and reached the target." % count_target)
        return
    current_player = 1
    _begin_count_turn()

func _add_ducks_for_turn(player: int, amount: int) -> void:
    var start_number := count_current + 1
    for _i in range(amount):
        count_current += 1
        duck_owners.append(player)
    count_turns.append({
        "player": player,
        "amount": amount,
        "start": start_number,
        "end": count_current
    })

func _render_ducks() -> void:
    if duck_grid == null:
        return
    _clear_container(duck_grid)
    for index in range(duck_owners.size()):
        duck_grid.add_child(DuckToken.new(index + 1, duck_owners[index]))

func _update_count_ui() -> void:
    if count_status_label == null:
        return
    count_total_label.text = str(count_current)
    count_progress_label.text = "%d / %d ducks" % [count_current, count_target]

    if phase == Phase.WAITING:
        count_status_label.text = "ROUND READY" if versus_computer else "PLAYER %d GOES FIRST" % current_player
        count_substatus_label.text = "Press START ROUND in the popup."
        count_message_label.text = "The flock is waiting."
    elif phase == Phase.COMPUTER:
        count_status_label.text = "COMPUTER'S TURN"
        count_substatus_label.text = "The computer is choosing."
        count_message_label.text = "Watch the new ducks appear."
    elif phase == Phase.PLAYER:
        count_status_label.text = "YOUR TURN" if versus_computer else _actor_name(current_player).to_upper() + "'S TURN"
        count_substatus_label.text = "Choose +1, +2, or +3."
        count_message_label.text = "Duck %d wins the round." % count_target

    if count_turns.is_empty():
        count_last_move_label.text = "No ducks placed yet."
        count_history_label.text = "-"
    else:
        var last := count_turns[count_turns.size() - 1]
        count_last_move_label.text = "%s chose +%d duck%s  (%d to %d)" % [
            _actor_name(int(last["player"])),
            int(last["amount"]),
            "" if int(last["amount"]) == 1 else "s",
            int(last["start"]),
            int(last["end"])
        ]
        var recent: Array[String] = []
        var start_index := maxi(0, count_turns.size() - 4)
        for index in range(start_index, count_turns.size()):
            var turn := count_turns[index]
            recent.append("%s +%d" % [_actor_name(int(turn["player"])), int(turn["amount"])])
        count_history_label.text = "   |   ".join(PackedStringArray(recent))

    _apply_turn_banner(count_turn_panel, count_status_label)
    if not versus_computer:
        count_total_label.add_theme_color_override("font_color", _player_color(current_player))
    var remaining := count_target - count_current
    for index in range(count_choice_buttons.size()):
        var amount := index + 1
        if not versus_computer:
            _apply_player_button(count_choice_buttons[index], current_player)
        count_choice_buttons[index].disabled = phase != Phase.PLAYER or amount > remaining

# -----------------------------------------------------------------------------
# Shared game shell, ready popup, result popup
# -----------------------------------------------------------------------------

func _build_game_shell(title_text: String, subtitle_text: String, setup_callback: Callable) -> VBoxContainer:
    var outer := MarginContainer.new()
    outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    outer.add_theme_constant_override("margin_left", 20)
    outer.add_theme_constant_override("margin_right", 20)
    outer.add_theme_constant_override("margin_top", 20)
    outer.add_theme_constant_override("margin_bottom", 20)
    screen_host.add_child(outer)

    var main := VBoxContainer.new()
    main.size_flags_vertical = Control.SIZE_EXPAND_FILL
    main.add_theme_constant_override("separation", 12)
    outer.add_child(main)

    var header := VBoxContainer.new()
    header.custom_minimum_size.y = 48
    main.add_child(header)
    var title_box := VBoxContainer.new()
    title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    header.add_child(title_box)
    var title := Label.new()
    title.text = title_text
    title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    title.add_theme_color_override("font_color", INK)
    title.add_theme_font_size_override("font_size", 32)
    title_box.add_child(title)
    var subtitle := Label.new()
    subtitle.text = subtitle_text
    subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    subtitle.add_theme_color_override("font_color", Color("#526780"))
    subtitle.add_theme_font_size_override("font_size", 15)
    title_box.add_child(subtitle)

    var nav := HBoxContainer.new()
    nav.add_theme_constant_override("separation", 8)
    header.add_child(nav)
    var setup_button := _make_button("Setup", false)
    setup_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    setup_button.custom_minimum_size = Vector2(120, 48)
    setup_button.pressed.connect(setup_callback)
    nav.add_child(setup_button)
    var main_menu := _make_button("Menu", false)
    main_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    main_menu.custom_minimum_size = Vector2(115, 48)
    main_menu.pressed.connect(_show_main_menu)
    nav.add_child(main_menu)
    return main

func _show_ready_popup(title_text: String, body_text: String, start_callback: Callable) -> void:
    _hide_ready_popup()
    ready_overlay = Control.new()
    ready_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    ready_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
    ready_overlay.z_index = 200
    screen_host.add_child(ready_overlay)

    var dim := ColorRect.new()
    dim.color = Color(0.10, 0.20, 0.35, 0.38)
    dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    dim.mouse_filter = Control.MOUSE_FILTER_STOP
    ready_overlay.add_child(dim)

    var center := CenterContainer.new()
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    center.mouse_filter = Control.MOUSE_FILTER_IGNORE
    ready_overlay.add_child(center)

    var panel := PanelContainer.new()
    panel.custom_minimum_size = Vector2(460, 280)
    panel.add_theme_stylebox_override("panel", _style(PAPER, 18, 3, Color("#cadcf1")))
    center.add_child(panel)
    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", 36)
    margin.add_theme_constant_override("margin_right", 36)
    margin.add_theme_constant_override("margin_top", 28)
    margin.add_theme_constant_override("margin_bottom", 28)
    panel.add_child(margin)
    var box := VBoxContainer.new()
    box.alignment = BoxContainer.ALIGNMENT_CENTER
    box.add_theme_constant_override("separation", 18)
    margin.add_child(box)

    var title := Label.new()
    title.text = title_text
    title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_color_override("font_color", INK)
    title.add_theme_font_size_override("font_size", 32)
    box.add_child(title)
    var body := Label.new()
    body.text = body_text
    body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    body.add_theme_color_override("font_color", MUTED)
    body.add_theme_font_size_override("font_size", 19)
    box.add_child(body)
    var start_button := _make_button("START ROUND", true)
    start_button.custom_minimum_size = Vector2(250, 50)
    start_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    start_button.pressed.connect(start_callback)
    box.add_child(start_button)

func _hide_ready_popup() -> void:
    if ready_overlay != null and is_instance_valid(ready_overlay):
        if ready_overlay.get_parent() != null:
            ready_overlay.get_parent().remove_child(ready_overlay)
        ready_overlay.queue_free()
    ready_overlay = null

func _finish_round(winner: int, explanation: String) -> void:
    phase = Phase.GAME_OVER
    if game_mode == GameMode.NIM:
        _render_nim_rows()
        _update_nim_ui()
    elif game_mode == GameMode.COUNTING:
        _update_count_ui()
    _show_result_overlay(winner, explanation)

func _show_result_overlay(winner: int, explanation: String) -> void:
    if result_overlay != null and is_instance_valid(result_overlay):
        result_overlay.queue_free()

    result_overlay = Control.new()
    result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
    result_overlay.z_index = 300
    screen_host.add_child(result_overlay)

    var dim := ColorRect.new()
    dim.color = Color(0.10, 0.20, 0.35, 0.38)
    dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    dim.mouse_filter = Control.MOUSE_FILTER_STOP
    result_overlay.add_child(dim)
    var center := CenterContainer.new()
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    center.mouse_filter = Control.MOUSE_FILTER_IGNORE
    result_overlay.add_child(center)

    var panel := PanelContainer.new()
    panel.custom_minimum_size = Vector2(460, 300)
    center.add_child(panel)
    var human_win := not versus_computer or winner == 1
    var result_color := Color("#15803d") if human_win else Color("#dc2626")
    var result_tint := Color("#f0fdf4") if human_win else Color("#fff1f2")
    var result_border := Color("#22c55e") if human_win else Color("#ef4444")
    if not versus_computer:
        result_color = _player_color(winner)
        result_tint = _player_tint(winner)
        result_border = result_color
    panel.add_theme_stylebox_override("panel", _style(result_tint, 18, 4, result_border))
    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", 34)
    margin.add_theme_constant_override("margin_right", 34)
    margin.add_theme_constant_override("margin_top", 26)
    margin.add_theme_constant_override("margin_bottom", 26)
    panel.add_child(margin)
    var box := VBoxContainer.new()
    box.alignment = BoxContainer.ALIGNMENT_CENTER
    box.add_theme_constant_override("separation", 12)
    margin.add_child(box)

    var title := Label.new()
    if versus_computer:
        title.text = "YOU WIN" if winner == 1 else "YOU LOSE"
    else:
        title.text = "PLAYER %d WINS!" % winner
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_color_override("font_color", result_color)
    title.add_theme_font_size_override("font_size", 62 if versus_computer else 40)
    var bold_font := FontVariation.new()
    bold_font.base_font = title.get_theme_font("font")
    bold_font.variation_embolden = 0.65
    title.add_theme_font_override("font", bold_font)
    box.add_child(title)

    var subtitle := Label.new()
    subtitle.text = explanation
    subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.add_theme_color_override("font_color", INK)
    subtitle.add_theme_font_size_override("font_size", 17)
    box.add_child(subtitle)

    var actions := VBoxContainer.new()
    actions.add_theme_constant_override("separation", 8)
    box.add_child(actions)
    var again := _make_button("PLAY AGAIN", true)
    again.custom_minimum_size = Vector2(150, 52)
    again.pressed.connect(_play_again)
    actions.add_child(again)
    var setup := _make_button("GAME SETUP", false)
    setup.custom_minimum_size = Vector2(145, 48)
    setup.pressed.connect(_return_to_current_setup)
    actions.add_child(setup)
    var menu := _make_button("MAIN MENU", false)
    menu.custom_minimum_size = Vector2(140, 48)
    menu.pressed.connect(_show_main_menu)
    actions.add_child(menu)

    result_overlay.modulate.a = 0.0
    var tween := create_tween()
    tween.tween_property(result_overlay, "modulate:a", 1.0, 0.22)
    _play_result_sound(human_win)

func _play_again() -> void:
    if game_mode == GameMode.NIM:
        _prepare_nim_round()
    elif game_mode == GameMode.COUNTING:
        _prepare_count_round()

func _return_to_current_setup() -> void:
    if game_mode == GameMode.NIM:
        _show_nim_setup()
    elif game_mode == GameMode.COUNTING:
        _show_count_setup()

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

func _player_color(player: int) -> Color:
    return PLAYER_ONE_COLOR if player == 1 else PLAYER_TWO_COLOR

func _player_tint(player: int) -> Color:
    return PLAYER_ONE_TINT if player == 1 else PLAYER_TWO_TINT

func _apply_turn_banner(panel: PanelContainer, label: Label) -> void:
    if versus_computer:
        panel.add_theme_stylebox_override("panel", _style(PAPER_2, 12, 1, Color("#cadcf1")))
        label.add_theme_color_override("font_color", INK)
        return
    var accent := _player_color(current_player)
    panel.add_theme_stylebox_override("panel", _style(_player_tint(current_player), 14, 3, accent))
    label.add_theme_color_override("font_color", accent)

func _apply_player_button(button: Button, player: int) -> void:
    var accent := _player_color(player)
    button.add_theme_stylebox_override("normal", _style(accent, 9, 1, accent))
    button.add_theme_stylebox_override("hover", _style(accent.lightened(0.10), 9, 1, accent))
    button.add_theme_stylebox_override("pressed", _style(accent.darkened(0.14), 9, 1, accent))
    button.add_theme_stylebox_override("disabled", _style(_player_tint(player), 9, 1, accent.lightened(0.55)))
    button.add_theme_color_override("font_disabled_color", accent.darkened(0.12))

func _actor_name(player: int) -> String:
    if versus_computer:
        return "You" if player == 1 else "Computer"
    return "Player %d" % player

func _is_computer_turn() -> bool:
    return versus_computer and current_player == 2

func _clear_screen() -> void:
    ready_overlay = null
    result_overlay = null
    if screen_host != null:
        _clear_container(screen_host)

func _clear_container(container: Node) -> void:
    for child in container.get_children():
        container.remove_child(child)
        child.queue_free()

func _style(bg: Color, radius: int = 10, border_width: int = 0, border_color: Color = Color.TRANSPARENT) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = bg
    style.corner_radius_top_left = radius
    style.corner_radius_top_right = radius
    style.corner_radius_bottom_left = radius
    style.corner_radius_bottom_right = radius
    if border_width > 0:
        style.border_width_left = border_width
        style.border_width_right = border_width
        style.border_width_top = border_width
        style.border_width_bottom = border_width
        style.border_color = border_color
    return style

func _make_button(text_value: String, primary: bool) -> Button:
    var button := Button.new()
    button.text = text_value
    button.focus_mode = Control.FOCUS_NONE
    button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
    button.add_theme_font_size_override("font_size", 18)
    button.add_theme_color_override("font_color", PAPER if primary else INK)
    button.add_theme_color_override("font_hover_color", PAPER if primary else INK)
    button.add_theme_color_override("font_pressed_color", PAPER if primary else INK)
    button.add_theme_color_override("font_disabled_color", Color("#677b92"))
    if primary:
        button.add_theme_stylebox_override("normal", _style(RED, 9, 1, RED_DARK))
        button.add_theme_stylebox_override("hover", _style(Color("#3275df"), 9, 1, RED_DARK))
        button.add_theme_stylebox_override("pressed", _style(RED_DARK, 9, 1, RED_DARK))
        button.add_theme_stylebox_override("disabled", _style(Color("#d8e5f5"), 9, 1, Color("#cad9eb")))
    else:
        button.add_theme_stylebox_override("normal", _style(PAPER_2, 9, 1, Color("#cadcf1")))
        button.add_theme_stylebox_override("hover", _style(Color("#f3f8ff"), 9, 1, Color("#a7c2e7")))
        button.add_theme_stylebox_override("pressed", _style(Color("#d5e5ff"), 9, 1, Color("#a7c2e7")))
        button.add_theme_stylebox_override("disabled", _style(Color("#edf2f8"), 9, 1, Color("#d8e1ed")))
    return button
