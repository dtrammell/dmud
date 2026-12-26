###
# Real-PTY interactive regression tests for the Session play loop
# (issue #33, SE run #1697 Step 5 fix loop 3 / workflow 55 Step 4.2).
#
# The unit/subprocess suite drives the game through pipes; these tests
# spawn `ruby -Ilib examples/example_world.rb` under a real stdlib PTY so
# the interactive TTY paths (Reline prompt drawing, Ctrl-D EOF, Ctrl-C
# SIGINT) execute exactly as a human terminal session would.
#
# WHY PTY and not pipes: IO#eof? blocking semantics, termios ISIG/ICANON
# handling of \x03/\x04, and Reline's prompt rendering only behave like
# production on a real terminal device.
###

require_relative 'test_helper'
require 'pty'

class PtyInteractiveTest < DMUDTestCase
	# Spawn the example world under a real PTY and run the block with the
	# master side and the child pid.
	#
	# WHY a separate writer handle: on this Ruby the PTY master yielded by
	# PTY.spawn is a read-only File — IO#write on it raises "not opened for
	# writing" — so all test input goes through a writable handle opened on
	# the same descriptor with autoclose: false, leaving the master owning
	# the fd lifecycle.
	#
	# WHY reap in ensure: a failed read or a flunk must never leave an
	# orphaned PTY child behind — the child is terminated and reaped
	# whenever it has not already exited (and re-aping an already-reaped
	# child raises ECHILD, which we swallow).
	def with_example_world_pty
		PTY.spawn('ruby', '-Ilib', example_world_path) do |master, _slave, pid|
			writer = IO.for_fd(master.fileno, 'w', autoclose: false)
			begin
				yield master, writer, pid
			ensure
				begin
					unless Process.waitpid(pid, Process::WNOHANG)
						Process.kill('KILL', pid)
						Process.wait(pid)
					end
				rescue PTY::ChildExited, Errno::ECHILD, Errno::ESRCH
					nil
				end
				master.close unless master.closed?
			end
		end
	end

	# Read from the PTY master until the expected String appears in the
	# accumulated output.
	#
	# Inputs:
	#   master   => the PTY master IO
	#   expected => String substring to wait for
	#   timeout  => seconds to wait before flunking (default 10, per the
	#               staging catch conventions)
	# Output: the full accumulated output buffer (including everything read
	# while waiting).
	# Raises: Minitest::Assertion on timeout.
	#
	# WHY String.new: the buffer is mutated with << and must not trip the
	# chilled-string literal warnings under -w.
	def read_until(master, expected, timeout: 10)
		deadline = Time.now + timeout
		buffer = String.new
		until buffer.include?(expected)
			remaining = deadline - Time.now
			if remaining <= 0
				flunk("timed out after #{timeout}s waiting for #{expected.inspect}; got: #{buffer.inspect}")
			end
			readable = IO.select([master], nil, nil, remaining)
			next if readable.nil? || readable.empty?
			chunk = nil
			begin
				chunk = master.read_nonblock(4096)
			rescue Errno::EIO, Errno::EAGAIN, Errno::EWOULDBLOCK, IO::WaitReadable
				# Errno::EIO: the PTY child has exited and the master is at
				# end-of-medium; keep looping so the pending buffered output
				# still drains until the timeout proves the expectation wrong.
				chunk = nil
			end
			buffer << chunk if chunk
		end
		return buffer
	end

	# Issue #33 (a): on a real TTY the prompt must render BEFORE any input
	# is written.  Derivation: issue #33 / #21 AC — the pre-query
	# `$stdin.eof?` block used to hang the turn before Reline drew
	# `Leeroy Jenkins: Command> `; after the `!$stdin.tty?` guard the first
	# read of the master delivers the prompt with zero input bytes sent.
	# The output also carries no literal backslash-n text (TC-1502-077
	# convention).
	def test_pty_prompt_renders_before_input
		with_example_world_pty do |master, _writer, _pid|
			buffer = read_until(master, 'Leeroy Jenkins: Command> ', timeout: 10)
			# Derivation: TC-1502-077/#21 AC — no literal "\n" text anywhere.
			refute_includes buffer, '\\n'
			# Derivation: the initial spawn describe delivered the Game
			# Lobby location ahead of the prompt (#13 default_start).
			assert_includes buffer, 'Location: Game Lobby'
		end
	end

	# Issue #33 (b): interactive move, second prompt, and Ctrl-D (\x04)
	# clean exit.  Derivation: workflow 55 Step 4.2 — the move lands in the
	# Foyer, the next prompt draws before further input, and EOF at the
	# empty Reline line makes query return :eof, which exits with status 0
	# after the Farewell line (#33 fix).
	def test_pty_interactive_move_and_ctrl_d_exit
		with_example_world_pty do |master, writer, pid|
			read_until(master, 'Leeroy Jenkins: Command> ', timeout: 10)
			# Zero input bytes were sent before the prompt above; now move.
			writer.write("move foyer\n")
			# Derivation: same scripted playthrough as TC-1697-096 — the
			# Lobby -> Foyer move delivers the Foyer location.
			read_until(master, 'Location: Foyer', timeout: 10)
			# The SECOND prompt draws before any further input is written.
			read_until(master, 'Leeroy Jenkins: Command> ', timeout: 10)
			# \x04 is the tty VEOF char: ICANON delivers EOF to Reline at the
			# empty line, readline returns nil, query reports :eof.
			writer.write("\x04")
			read_until(master, 'Farewell, Leeroy Jenkins.', timeout: 10)
			_dead_pid, status = Process.wait2(pid)
			assert status.success?, "expected exit 0, got #{status.exitstatus}"
		end
	end

	# Issue #33 (c): interactive Ctrl-C (\x03 / SIGINT) at the live prompt.
	# Derivation: RULING/unchanged exit behavior (#5) — PTY.spawn leaves
	# the slave termios at defaults, where ISIG is enabled, so writing the
	# VINTR character \x03 delivers SIGINT to the child's foreground
	# process group; the Interrupt rescue in Session#start exits cleanly
	# with status 0 after the Farewell line.
	def test_pty_interactive_ctrl_c_exit
		with_example_world_pty do |master, writer, pid|
			# Wait for the live prompt first so the signal lands while
			# Reline is actually reading, like a real human Ctrl-C.
			read_until(master, 'Leeroy Jenkins: Command> ', timeout: 10)
			writer.write("\x03")
			read_until(master, 'Farewell, Leeroy Jenkins.', timeout: 10)
			_dead_pid, status = Process.wait2(pid)
			assert status.success?, "expected exit 0, got #{status.exitstatus}"
		end
	end
end
