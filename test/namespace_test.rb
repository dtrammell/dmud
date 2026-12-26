###
# Milestone 1 test cases — Section A: Namespace & Gem Layout.
#
# Covers TC-1697-001..008 from tests/TEST-CASES-ISSUE-32.md (issue #32,
# AC-1, Q5): all engine classes defined under module DMUD, zero top-level
# constant leakage from `require 'dmud'`, `include DMUD` for world
# scripts, the lib/dmud/realm.rb file layout, packaged-gem namespace
# isolation, and idempotent double requires.
###

require_relative 'test_helper'
require 'tmpdir'

class NamespaceTest < DMUDTestCase
	# All 11 engine class names, exactly as specified by AC-1/Q5.
	DMUD_CLASS_NAMES = %w[
		DMUDObject Realm Region Area Gate MobileObject NPC MOB Item Player Session
	].freeze

	# TC-1697-001: all 11 DMUD classes are defined under module DMUD.
	# Derivation: AC-1 & Step 2 Design §1–§2 (namespace + inheritance tree:
	# Realm/Region/Area/Gate/MobileObject/Session < DMUDObject;
	# NPC/MOB/Item/Player < MobileObject).
	def test_001_all_classes_defined_under_dmud
		script = <<~'RUBY'
			classes = %w[DMUDObject Realm Region Area Gate MobileObject NPC MOB Item Player Session]
			classes.each do |c|
				raise "#{c} missing from DMUD" unless DMUD.const_defined?(c.to_sym, false)
			end
			%w[Realm Region Area Gate MobileObject Session].each do |c|
				klass = DMUD.const_get(c)
				raise "#{c} must inherit from DMUD::DMUDObject" unless klass.superclass == DMUD::DMUDObject
			end
			%w[NPC MOB Item Player].each do |c|
				klass = DMUD.const_get(c)
				raise "#{c} must inherit from DMUD::MobileObject" unless klass.superclass == DMUD::MobileObject
			end
			puts 'OK'
		RUBY
		stdout, stderr, status = Open3.capture3('ruby', '-Ilib', '-rdmud', '-e', script)
		assert status.success?, "expected exit 0, stderr: #{stderr}"
		assert_equal "OK\n", stdout
	end

	# TC-1697-002: `require 'dmud'` defines zero top-level global constants.
	# Derivation: AC-1 verbatim — "require 'dmud' defines no top-level
	# global Area, Gate, Item, Player, Region, Realm, or Session constants".
	def test_002_require_dmud_no_top_level_leaks
		script = <<~'RUBY'
			%w[DMUDObject Realm Region Area Gate MobileObject NPC MOB Item Player Session].each do |c|
				raise "top-level leak: #{c}" if Object.const_defined?(c.to_sym, false)
			end
			puts 'CLEAN'
		RUBY
		stdout, stderr, status = Open3.capture3('ruby', '-Ilib', '-rdmud', '-e', script)
		assert status.success?, "expected exit 0, stderr: #{stderr}"
		assert_equal "CLEAN\n", stdout
	end

	# TC-1697-003: `include DMUD` exposes all classes cleanly for world
	# scripts.  Derivation: Q5 & Step 2 Design §1 ("world scripts can
	# `include DMUD` at the top").
	def test_003_include_dmud_exposes_classes
		script = <<~'RUBY'
			include DMUD
			raise 'Realm mismatch' unless Realm.equal?(DMUD::Realm)
			raise 'Region mismatch' unless Region.equal?(DMUD::Region)
			raise 'Area mismatch' unless Area.equal?(DMUD::Area)
			raise 'Gate mismatch' unless Gate.equal?(DMUD::Gate)
			raise 'Player mismatch' unless Player.equal?(DMUD::Player)
			raise 'Session mismatch' unless Session.equal?(DMUD::Session)
			raise 'Item mismatch' unless Item.equal?(DMUD::Item)
			raise 'NPC mismatch' unless NPC.equal?(DMUD::NPC)
			raise 'MOB mismatch' unless MOB.equal?(DMUD::MOB)
			puts 'OK'
		RUBY
		stdout, stderr, status = Open3.capture3('ruby', '-Ilib', '-rdmud', '-e', script)
		assert status.success?, "expected exit 0, stderr: #{stderr}"
		assert_equal "OK\n", stdout
	end

	# TC-1697-004: lib/dmud/realm.rb exists and lib/dmud.rb requires all 8
	# files via require_relative, with realm loaded after dmud_object.
	# Derivation: Step 2 Design §1 + Unchanged GemLayoutTest conventions.
	def test_004_realm_file_and_require_relative_layout
		assert File.exist?('lib/dmud/realm.rb'), 'lib/dmud/realm.rb should exist'
		content = File.read('lib/dmud.rb')
		%w[dmud_object realm region area gate mobile_object player session].each do |stem|
			assert_match(/require_relative\s+['"]dmud\/#{stem}['"]/, content,
				"lib/dmud.rb should require_relative dmud/#{stem}")
		end
		# realm must be required after dmud_object (Step 2 Design §1).
		assert_operator content.index("'dmud/dmud_object'"), :<, content.index("'dmud/realm'")
		refute_match(/require\s+['"]\.\//, content, 'no require "./..." lines allowed')
	end

	# TC-1697-005: examples/example_world.rb uses `require 'dmud'` followed
	# by `include DMUD`, with no individual lib requires and no
	# game_entrance references.  Derivation: AC-1 & Step 2 Design §1.
	def test_005_example_world_require_and_include
		content = File.read(example_world_path)
		require_idx = content.index("require 'dmud'")
		include_idx = content.index('include DMUD')
		refute_nil require_idx, "example world should contain require 'dmud'"
		refute_nil include_idx, 'example world should contain include DMUD'
		assert_operator require_idx, :<, include_idx, 'require must come before include'
		refute_match(/require_relative/, content)
		refute_match(/require\s+['"]dmud\//, content)
		refute_match(/game_entrance/, content)
	end

	# TC-1697-006: DMUD::MobileObject class name is preserved (no
	# MovableObject).  Derivation: Unchanged TC-1502-007 under module DMUD.
	def test_006_mobile_object_class_name_preserved
		assert DMUD.const_defined?(:MobileObject, false), 'DMUD::MobileObject should be defined'
		refute DMUD.const_defined?(:MovableObject, false), 'DMUD::MovableObject should not be defined'
		refute Object.const_defined?(:MovableObject, false), 'no top-level MovableObject leak'
	end

	# TC-1697-007: packaged gem ships lib/dmud/realm.rb and enforces
	# namespace isolation outside the repo.  Derivation: AC-1 + packaging
	# seam (gem build + isolated install + unrelated cwd subprocess).
	def test_007_packaged_gem_namespace_isolation
		_stdout, stderr, status = Open3.capture3('gem', 'build', 'dmud.gemspec')
		assert status.success?, "gem build failed: #{stderr}"
		gem_file = Dir.glob('dmud-*.gem').first
		refute_nil gem_file, 'expected a built gem'
		Dir.mktmpdir do |gem_home|
			_stdout, stderr, status = Open3.capture3(
				'gem', 'install', '--install-dir', gem_home, gem_file, '--no-document'
			)
			assert status.success?, "gem install failed: #{stderr}"
			Dir.mktmpdir do |cwd|
				env = { 'GEM_HOME' => gem_home, 'GEM_PATH' => gem_home }
				script = <<~'RUBY'
					require 'dmud'
					raise 'top-level Realm leak' if Object.const_defined?(:Realm, false)
					puts DMUD::Realm.new(name: 'Pkg').id
				RUBY
				stdout, stderr, status = Open3.capture3(env, 'ruby', '-e', script, chdir: cwd)
				assert status.success?, "require from installed gem failed: #{stderr}"
				# Derivation: DMUDObject#id is a SecureRandom UUID string.
				assert_match(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\n\z/, stdout)
			end
		end
	ensure
		Dir.glob('dmud-*.gem').each { |f| File.delete(f) }
	end

	# TC-1697-008: double `require 'dmud'` is idempotent under module DMUD.
	# Derivation: Unchanged TC-1502-015 — standard require semantics guard.
	def test_008_double_require_idempotent
		before = DMUD_CLASS_NAMES.map { |c| DMUD.const_get(c) }
		result = require_relative '../lib/dmud'
		refute result, 'second require_relative should return false'
		after = DMUD_CLASS_NAMES.map { |c| DMUD.const_get(c) }
		before.zip(after).each do |a, b|
			assert a.equal?(b), 'DMUD::* constants must remain identical after a second require'
		end
	end
end