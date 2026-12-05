#!/usr/bin/env python3
"""Exercise real Byobu in an isolated home and tmux socket."""

import atexit
import fcntl
import os
import pathlib
import pty
import secrets
import select
import shutil
import signal
import struct
import subprocess
import sys
import termios
import time

repo = pathlib.Path(__file__).resolve().parent.parent
omz = os.environ.get("TEST_REAL_OMZ")
byobu = shutil.which("byobu-tmux")
tmux = shutil.which("tmux")
if not (omz and pathlib.Path(omz, "oh-my-zsh.sh").is_file() and byobu and tmux):
    sys.exit("Set TEST_REAL_OMZ to an oh-my-zsh checkout and install byobu-tmux and tmux.")

scratch = repo / "tests" / f".rt-{secrets.token_hex(8)}"
home = scratch / "home"
socket = scratch / "tmux.sock"
if len(os.fsencode(socket)) >= 104:
    sys.exit("The checkout path is too long for an isolated tmux socket.")
scratch.mkdir(mode=0o700)


def remove_scratch() -> None:
    """Remove this test's files, including any late Homebrew cache writes.

    Args:
        None.

    Returns:
        None.

    Example:
        remove_scratch()
    """
    # Never remove the socket of a running test server, even if setup failed
    # before the main test recorded its PID.
    if socket.exists():
        socket_env = {"HOME": str(home), "PATH": "/usr/bin:/bin", "TMPDIR": str(scratch / "tmp")}
        subprocess.run(
            [tmux, "-S", str(socket), "kill-server"],
            env=socket_env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=10,
            check=False,
        )
        probe = subprocess.run(
            [tmux, "-S", str(socket), "has-session"],
            env=socket_env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=10,
            check=False,
        )
        if probe.returncode == 0:
            raise RuntimeError(f"Isolated tmux server is still running: {socket}")
    # Homebrew can finish a cache write after its parent shell exits. Keep
    # checking briefly after removal so it cannot leave a recreated directory.
    absent_checks = 0
    for _ in range(120):
        try:
            shutil.rmtree(scratch)
        except FileNotFoundError:
            pass
        except OSError:
            absent_checks = 0
        else:
            absent_checks = 0
        if not scratch.exists():
            absent_checks += 1
            if absent_checks >= 32:
                return
        time.sleep(0.25)
    raise RuntimeError(f"Could not remove isolated test directory: {scratch}")


atexit.register(remove_scratch)
for folder in (home, scratch / "bin", scratch / "tmp", scratch / "run"):
    folder.mkdir(parents=True)
shutil.copytree(
    omz, home / ".oh-my-zsh", ignore=shutil.ignore_patterns(".git", ".env", ".env.*", "custom")
)
shutil.copytree(repo / ".byobu", home / ".byobu", copy_function=os.symlink)
# The default updates indicator runs "brew outdated" in the background and
# can outlive tmux. Keep the real bar and clock without starting that check.
(home / ".byobu" / "status").write_text(
    'screen_upper_left="color"\ntmux_left="logo"\ntmux_right="date time"\n'
)
shutil.copytree(repo / ".config" / "ghostty", home / ".config" / "ghostty")
shutil.copyfile(repo / ".zshrc", home / ".zshrc")
with (home / ".zshrc").open("a") as zshrc:
    # Wait until zsh is actually at its prompt before sending test commands.
    zshrc.write(
        '\n_terminal_test_ready() { print -r -- "$TTY" >> "$HOME/ready"; }\n'
        'autoload -Uz add-zsh-hook\nadd-zsh-hook precmd _terminal_test_ready\n'
    )
(home / ".zprofile").write_text("export TEST_LOGIN_LOADED=yes\n")
(home / ".hushlogin").touch()
# Every tmux call made by Byobu uses the test socket, including its initial
# session lookup. The wrapper always runs the real tmux executable.
wrapper = scratch / "bin" / "tmux"
wrapper.write_text(f'#!/bin/sh\nexec "{tmux}" -S "$TEST_SOCKET" "$@"\n')
wrapper.chmod(0o755)
# Byobu's housekeeping normally calls killall and removes an old global
# screen flag. Neither is safe in a test that shares a machine with others.
for name in ("killall", "pkill"):
    blocker = scratch / "bin" / name
    blocker.write_text("#!/bin/sh\nexit 0\n")
    blocker.chmod(0o755)
rm = scratch / "bin" / "rm"
rm.write_text(
    '#!/bin/sh\nfor arg do case "$arg" in /var/run/screen/*) exit 0;; esac; done\n'
    'exec /bin/rm "$@"\n'
)
rm.chmod(0o755)
env = {
    "HOME": str(home),
    "USER": scratch.name[1:],
    "LOGNAME": scratch.name[1:],
    "PATH": f"{scratch / 'bin'}:{pathlib.Path(byobu).parent}:/usr/bin:/bin:/usr/sbin:/sbin",
    "SHELL": "/bin/sh",
    "TERM": "xterm-256color",
    "LANG": "en_US.UTF-8",
    "TMPDIR": str(scratch / "tmp"),
    "XDG_CONFIG_HOME": str(home / ".config"),
    "XDG_CACHE_HOME": str(home / ".cache"),
    "XDG_DATA_HOME": str(home / ".local" / "share"),
    "BYOBU_CONFIG_DIR": str(home / ".byobu"),
    "BYOBU_RUN_DIR": str(scratch / "run"),
    "TEST_SOCKET": str(socket),
    "CLAUDECODE": "1",
    "HOMEBREW_NO_AUTO_UPDATE": "1",
    # Avoid an unrelated Homebrew API download outliving the test shells.
    "HOMEBREW_NO_INSTALL_FROM_API": "1",
    "HOMEBREW_NO_INSTALL_CLEANUP": "1",
    "HOMEBREW_NO_ANALYTICS": "1",
    "HOMEBREW_CACHE": str(scratch / "brew-cache"),
}
resources = os.environ.get("TEST_GHOSTTY_RESOURCES")
if resources:
    env["GHOSTTY_RESOURCES_DIR"] = resources

# Exercise cleanup of real Homebrew cache files without launching an update.
brew = shutil.which("brew", path=env["PATH"])
if brew:
    subprocess.run(
        [brew, "commands", "--quiet"],
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=45,
        check=True,
    )

pid: int | None = None
master: int | None = None
server_pid: int | None = None


def command(*args: str) -> str:
    """Run real tmux on the test socket.

    Args:
        *args: Arguments passed to tmux.

    Returns:
        The command's standard output, without surrounding whitespace.

    Example:
        command("list-sessions")
    """
    return subprocess.run(
        [tmux, "-S", str(socket), *args],
        env=env,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        timeout=10,
        check=True,
    ).stdout.strip()


def wait_for(path: pathlib.Path) -> str:
    """Wait for a shell to create a result file.

    Args:
        path: The result file in the test home.

    Returns:
        The file contents, without surrounding whitespace.

    Example:
        wait_for(home / "first")
    """
    for _ in range(150):
        if path.exists():
            return path.read_text().strip()
        if master is not None and select.select([master], [], [], 0.1)[0]:
            try:
                os.read(master, 65536)
            except OSError:
                pass
        else:
            time.sleep(0.1)
    raise AssertionError(f"Timed out waiting for {path.name}")


try:
    pid, master = pty.fork()
    if pid == 0:
        launcher = str(home / ".config" / "ghostty" / "start")
        os.execve(launcher, [launcher], env)
    fcntl.ioctl(master, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))

    # Byobu briefly creates a housekeeping window before the real shell.
    # Match the shell's terminal, not the first window returned by tmux.
    for _ in range(150):
        try:
            ready = home / "ready"
            terminals = set(ready.read_text().splitlines()) if ready.exists() else set()
            panes = command("list-panes", "-a", "-F", "#{window_id} #{pane_tty}")
            matches = [line.split(" ", 1)[0] for line in panes.splitlines() if line.split(" ", 1)[1] in terminals]
            if matches:
                first = matches[0]
                break
        except subprocess.CalledProcessError:
            pass
        if select.select([master], [], [], 0.1)[0]:
            os.read(master, 65536)
        else:
            time.sleep(0.1)
    else:
        raise AssertionError("Byobu did not start an interactive shell")

    server_pid = int(command("display-message", "-p", "#{pid}"))
    status_left = command("show-option", "-gv", "status-left")
    status_right = command("show-option", "-gv", "status-right")
    # Newer Byobu replaces the status commands with asynchronously updated
    # tmux options; both forms are its own status bar.
    assert "byobu-status" in status_left or "@byobu_status_left" in status_left, status_left
    assert "byobu-status" in status_right or "@byobu_status_right" in status_right, status_right
    assert command("show-option", "-gv", "status") == "on"
    assert command("show-option", "-gv", "prefix") == "F12"
    assert command("show-option", "-gv", "default-shell") == "/bin/zsh"
    assert "%Y-%m-%d" in command("show-option", "-gv", "status-right")
    assert time.strftime("%Y-%m-%d") in command("display-message", "-p", "#{T:status-right}")

    for name in ("first", "second"):
        window = first if name == "first" else command("new-window", "-dP", "-F", "#{window_id}")
        for _ in range(150):
            ready = home / "ready"
            if ready.exists() and len(set(ready.read_text().splitlines())) >= (1 if name == "first" else 2):
                time.sleep(0.3)
                break
            time.sleep(0.1)
        else:
            raise AssertionError(f"{name} shell never reached a prompt:\n{command('capture-pane', '-p', '-t', window)}")
        # Record actual zsh state, rather than relying on the pane command name.
        check = (
            f'print -r -- "login=$options[login] interactive=$options[interactive] '
            f'omz=$+functions[omz] profile=$TEST_LOGIN_LOADED '
            f'ghostty=$+_ghostty_state" > "$HOME/{name}"'
        )
        try:
            command("send-keys", "-t", window, "-l", check)
        except subprocess.CalledProcessError as error:
            raise RuntimeError(f"Could not send input to the test shell: {error.stderr}") from error
        time.sleep(1)
        command("send-keys", "-t", window, "C-m")
        try:
            result = wait_for(home / name)
        except AssertionError as error:
            pane = command("capture-pane", "-p", "-t", window)
            raise AssertionError(f"{error}\nPane output:\n{pane}") from error
        expected = "login=on interactive=on omz=1 profile=yes"
        assert expected in result, f"{name}: {result}"
        if resources:
            assert "ghostty=1" in result, f"{name}: {result}"
        print(f"{name} window: {result}")

    # Running the launcher from a real pane must not open another session.
    before = command("list-sessions", "-F", "#{session_id}").splitlines()
    command("send-keys", "-t", first, "-l", '"$HOME/.config/ghostty/start"')
    command("send-keys", "-t", first, "C-m")
    time.sleep(1)
    command("send-keys", "-t", first, "-l", 'print -r -- "$TMUX" > "$HOME/nested"')
    command("send-keys", "-t", first, "C-m")
    assert wait_for(home / "nested").startswith(f"{socket},")
    assert command("list-sessions", "-F", "#{session_id}").splitlines() == before
    print("Byobu status, F12 binding and nested-launch protection passed.")

    # Force the real tmux executable to fail by pointing it at a socket in a
    # nonexistent directory. The launcher must explain the failure and leave
    # an interactive login shell, without ever touching the default socket.
    command("kill-server")
    os.close(master)
    master = None
    for _ in range(30):
        if os.waitpid(pid, os.WNOHANG)[0]:
            break
        time.sleep(0.1)
    else:
        raise RuntimeError(f"Byobu test client did not exit: {pid}")
    pid = None
    (home / "ready").unlink()
    fallback_env = dict(env, TEST_SOCKET=str(home / "nonexistent" / "tmux.sock"))
    pid, master = pty.fork()
    if pid == 0:
        launcher = str(home / ".config" / "ghostty" / "start")
        os.execve(launcher, [launcher], fallback_env)
    fcntl.ioctl(master, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
    output = b""
    for _ in range(300):
        if select.select([master], [], [], 0.1)[0]:
            output += os.read(master, 65536)
        if b"Ghostty: Byobu failed" in output and (home / "ready").exists():
            break
    else:
        raise AssertionError("Real Byobu failure did not report an error and reach a shell")
    time.sleep(0.3)
    os.write(
        master,
        b'print -r -- "login=$options[login] interactive=$options[interactive] '
        b'omz=$+functions[omz]" > "$HOME/fallback"\r',
    )
    assert wait_for(home / "fallback") == "login=on interactive=on omz=1"
    print("Real Byobu failure reported; fallback login zsh accepted a command.")
    if pathlib.Path(env["HOMEBREW_CACHE"]).exists():
        print("Homebrew cache was confined to the isolated test directory.")
finally:
    if socket.exists():
        subprocess.run(
            [tmux, "-S", str(socket), "kill-server"],
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=10,
            check=False,
        )
    if master is not None:
        os.close(master)
    if pid:
        try:
            os.kill(pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        # A detached client can take a moment to exit after its pty closes.
        for _ in range(30):
            if os.waitpid(pid, os.WNOHANG)[0]:
                break
            time.sleep(0.1)
        else:
            os.kill(pid, signal.SIGKILL)
            for _ in range(30):
                if os.waitpid(pid, os.WNOHANG)[0]:
                    break
                time.sleep(0.1)
            else:
                raise RuntimeError(f"Terminal test child did not exit: {pid}")
    if server_pid is not None:
        for _ in range(50):
            server = subprocess.run(
                ["/bin/ps", "-p", str(server_pid), "-o", "stat="],
                env=env,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                check=False,
            )
            if server.returncode != 0 or server.stdout.strip().startswith("Z"):
                break
            time.sleep(0.1)
        else:
            raise RuntimeError(f"Isolated tmux server did not exit: {server_pid}")
    remove_scratch()
    atexit.unregister(remove_scratch)
    print("Isolated tmux server stopped and test files removed.")
