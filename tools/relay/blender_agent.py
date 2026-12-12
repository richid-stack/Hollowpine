# Runs inside the real Blender window on the relay machine. Every half second it looks for numbered Python files in
# /tmp/relay_in, runs each one in this live Blender session, and writes what it printed to /tmp/relay_out.
import bpy, os, io, traceback, contextlib
IN, OUT = "/tmp/relay_in", "/tmp/relay_out"
os.makedirs(IN, exist_ok=True); os.makedirs(OUT, exist_ok=True)

def poll():
    for name in sorted(os.listdir(IN)):
        if not name.endswith(".py"): continue
        path = os.path.join(IN, name)
        code = open(path).read(); os.remove(path)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(buf):
            try: exec(compile(code, name, "exec"), {"bpy": bpy, "__name__": "__relay__"})
            except Exception: traceback.print_exc()
        for win in bpy.context.window_manager.windows:
            for area in win.screen.areas: area.tag_redraw()
        try: bpy.ops.wm.redraw_timer(type="DRAW_WIN_SWAP", iterations=1)
        except Exception: pass
        open(os.path.join(OUT, name + ".txt"), "w").write(buf.getvalue())
    return 0.5

bpy.app.timers.register(poll, persistent=True)
print("RELAY AGENT READY")
