extends SceneTree
var game: Node
var observations := {}
func _initialize() -> void: run.call_deferred()
func settle() -> void:
 var deadline := Time.get_ticks_msec()+15000
 while game.busy or game.worker != null or game.coach.worker != null:
  await process_frame
  if Time.get_ticks_msec()>deadline: observations["timeout"]=true; return
 await process_frame
func run() -> void:
 game=load("res://scenes/main.tscn").instantiate()
 root.add_child(game)
 current_scene=game
 await process_frame
 game.qa_mode=true
 game.store=SaveStore.new("user://review_r1")
 game.profile=SaveStore.fresh_profile()
 game.begin_new()
 game.resume_at_counter()
 await settle()
 observations["hint_before_box"]=game.hint_button.visible
 game.coach.open_box()
 game._choose(4)
 observations["hint_after_box"]=game.hint_button.visible
 observations["box_closed"]=not game.modal_open
 game.show_phase()
 game.coach.proof={}
 game.coach.request_hint()
 game.toggle_pause()
 await settle()
 observations["proof_while_paused"]=game.coach.proof.get("status","")
 game.toggle_pause()
 await process_frame
 observations["hint_after_resume"]=game.coach.panel.get_node("Hint/Reason").text
 var state:=Prologue.checkpoint()
 var log:=Prologue.COUNTER.duplicate()
 for code in ["h2g1","e6d7","a2h2","h7h2"]:
  state=ChessRules.apply_action(state,ChessRules.find_action(state,code)).state
  log.append(code)
 var session={"phase":"battle","theme":"ink","board":state.to_dict(),"move_log":log}
 var audit:=SaveStore.audit_session(session)
 session.coach_history=audit.history
 session.intent={"mode":"guided","variant":"first","seed":0}
 observations["migration_trusted"]=audit.trusted
 observations["migration_history_before_resume"]=audit.history.get("snapshots",[]).size()
 game.profile.session=session
 game.resume_game()
 observations["history_after_resume"]=game.coach.history.snapshots.size()
 observations["resumed_checkpoint_is_current"]=game.coach.history.checkpoint.get("move_log",[])==log
 await settle()
 game.coach.history=CoachHistory.new()
 game.coach.open_recovery()
 observations["fallback_title"]=game.ui.get_node("Modal/Stack/Title").text
 game._choose(0)
 observations["fallback_log_size"]=game.move_log.size()
 observations["fallback_branches"]=game.coach.history.branches.size()
 observations["fallback_records"]=game.profile.campaign.records.size()
 observations["fallback_archived_moves"]=game.profile.campaign.get("last_branch",{}).get("moves",[]).size()
 await settle()
 var screened:=ChessRules.from_fen("C6K/8/8/p7/8/8/r7/7k w - - 0 1")
 var action:=ChessRules.find_action(screened,"a8a2")
 var result:=ChessRules.apply_action(screened,action)
 observations["black_screen_capture_legal"]=result.ok
 observations["black_screen_explanation"]=MovePreview.explain_loss(screened,result.state,action).text
 var defended:=ChessRules.from_fen("7K/6B1/8/4r3/3b4/8/8/7k w - - 0 1")
 action=ChessRules.find_action(defended,"g7e5")
 result=ChessRules.apply_action(defended,action)
 var loss:=MovePreview.explain_loss(defended,result.state,action)
 observations["defended_capture_legal"]=result.ok
 observations["defended_capture_explanation"]=loss.text
 observations["legal_recaptures"]=loss.recaptures.size()

 observations["choice_input"]=[]
 for overhead in [false,true]:
  for choice in [0,1]:
   await settle()
   game.coach.reset()
   game.board=Prologue.checkpoint()
   game.move_log=Prologue.COUNTER.duplicate()
   for code in ["h2g1","e6d7"]:
    game.board=ChessRules.apply_action(game.board,ChessRules.find_action(game.board,code)).state
    game.move_log.append(code)
   game.phase="battle"
   game.in_menu=false
   game.busy=false
   game.profile.settings.overhead=overhead
   game.apply_camera(false)
   game.view.present(game.board)
   game.show_phase()
   var rook_screen: Vector2=game.camera.unproject_position(game.view.to_global(BoardView.point(ChessRules.square("a2"))))
   var mouse:=InputEventMouseButton.new()
   mouse.button_index=MOUSE_BUTTON_LEFT
   mouse.position=rook_screen
   mouse.pressed=true
   game._unhandled_input(mouse)
   mouse.pressed=false
   game._unhandled_input(mouse)
   var slot: Node3D=game.view.rook_choice.get_node("Rook" if choice==0 else "Cannon")
   var button_screen: Vector2=game.camera.unproject_position(slot.global_position+Vector3.UP*.18)
   mouse.position=button_screen
   mouse.pressed=true
   game._unhandled_input(mouse)
   var before_size: int=game.move_log.size()
   mouse.pressed=false
   game._unhandled_input(mouse)
   observations.choice_input.append({"overhead":overhead,"choice":choice,"moves_on_release":game.move_log.size()-before_size,"last":game.move_log.back(),"selected":game.selected})
 await settle()
 var timed_state:=Prologue.checkpoint()
 for code in ["h2g1","e6d7","a2h2","h7h2"]:
  timed_state=ChessRules.apply_action(timed_state,ChessRules.find_action(timed_state,code)).state
 var start_ms:=Time.get_ticks_msec()
 var timed_proof:=CoachSolver.new().solve(timed_state,{"mode":"guided","variant":"first","seed":0},1)
 observations["solve_reported_ms"]=timed_proof.get("elapsed_ms",0)
 observations["solve_actual_ms"]=Time.get_ticks_msec()-start_ms
 observations["solve_result"]=timed_proof.status
 var invalid: Dictionary=game.profile.duplicate(true)
 invalid.session.coach="invalid type"
 observations["accepts_non_dictionary_coach"]=SaveStore._valid_profile(invalid)
 print(JSON.stringify(observations))
 var file:=FileAccess.open("res://review_results.json",FileAccess.WRITE)
 file.store_string(JSON.stringify(observations,"\t"));file.close()
 game.queue_free()
 await process_frame
 quit()
