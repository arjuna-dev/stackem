extends Node

signal token_received(token: String)
signal failed(message: String)

var button: Control
var _token_callback
var _error_callback


func start(client_id: String, target: Control) -> void:
	button = target
	_token_callback = JavaScriptBridge.create_callback(_on_token)
	_error_callback = JavaScriptBridge.create_callback(_on_error)
	var window = JavaScriptBridge.get_interface("window")
	window.stackemGoogleToken = _token_callback
	window.stackemGoogleError = _error_callback
	JavaScriptBridge.eval(bootstrap_script(client_id))
	button.modulate.a = 0.0
	button.item_rect_changed.connect(_place)
	get_viewport().size_changed.connect(_place)
	_place.call_deferred()


static func bootstrap_script(client_id: String) -> String:
	return """
	(() => {
	  const id = %s;
	  const holder = document.createElement('div');
	  holder.id = 'stackem-google-signin';
	  holder.style.cssText = 'position:fixed;z-index:10000;overflow:hidden;display:flex;align-items:center;justify-content:center';
	  document.body.appendChild(holder);
	  window.stackemGooglePlace = (x,y,w,h,vw,vh) => {
	    const canvas = document.querySelector('canvas');
	    if (!canvas) return;
	    const r = canvas.getBoundingClientRect();
	    const width = w*r.width/vw, height = h*r.height/vh;
	    const scale = Math.min(1,width/310,height/44);
	    Object.assign(holder.style, {
	      left:(r.left+(x+w/2)*r.width/vw)+'px',
	      top:(r.top+(y+h/2)*r.height/vh)+'px',
	      width:'310px',height:'44px',transformOrigin:'center',
	      transform:'translate(-50%%,-50%%) scale('+scale+')'
	    });
	  };
	  const ready = () => {
	    if (!window.google || !window.google.accounts) { window.stackemGoogleError('Google sign-in could not load.'); return; }
	    google.accounts.id.initialize({client_id:id,callback:r => window.stackemGoogleToken(r.credential)});
	    google.accounts.id.renderButton(holder,{theme:'filled_black',size:'large',text:'continue_with',width:300});
	  };
	  if (window.google && window.google.accounts) ready();
	  else { const s=document.createElement('script'); s.src='https://accounts.google.com/gsi/client'; s.onload=ready; s.onerror=() => window.stackemGoogleError('Google sign-in could not load.'); document.head.appendChild(s); }
	})();
	""" % JSON.stringify(client_id)

func _place() -> void:
	if not is_instance_valid(button):
		return
	var rect := button.get_global_rect()
	var viewport := get_viewport().get_visible_rect().size
	JavaScriptBridge.eval("window.stackemGooglePlace && window.stackemGooglePlace(%f,%f,%f,%f,%f,%f)" % [rect.position.x, rect.position.y, rect.size.x, rect.size.y, viewport.x, viewport.y])


func _on_token(args: Array) -> void:
	if not args.is_empty():
		token_received.emit(str(args[0]))


func _on_error(args: Array) -> void:
	failed.emit(str(args[0]) if not args.is_empty() else "Google sign-in failed.")


func set_visible(shown: bool) -> void:
	JavaScriptBridge.eval("{ const e=document.getElementById('stackem-google-signin'); if(e) e.style.display=%s; }" % JSON.stringify("flex" if shown else "none"))


func set_busy(busy: bool) -> void:
	JavaScriptBridge.eval("{ const e=document.getElementById('stackem-google-signin'); if(e) e.style.pointerEvents=%s; }" % JSON.stringify("none" if busy else "auto"))


func _exit_tree() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("document.getElementById('stackem-google-signin')?.remove(); delete window.stackemGooglePlace; delete window.stackemGoogleToken; delete window.stackemGoogleError;")
