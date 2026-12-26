###
# Tests for the gem packaging seam and dependency accuracy (#8, #20) —
# migrated to the Milestone 1 DMUD::* namespace (SE run #1697 Step 5
# Unit 1B).
###

require_relative 'test_helper'
require 'tmpdir'

class PackagingTest < DMUDTestCase
	# TC-1502-107: gem build dmud.gemspec succeeds.
	# Derivation: #20 AC "gem build ... works locally".
	def test_gem_build_succeeds
		_stdout, stderr, status = Open3.capture3('gem', 'build', 'dmud.gemspec')
		assert status.success?, "gem build failed: #{stderr}"
		assert Dir.glob('dmud-*.gem').any?, 'expected a .gem file to be produced'
	ensure
		Dir.glob('dmud-*.gem').each { |f| File.delete(f) }
	end

	# TC-1502-108: gem install into an isolated temp GEM_HOME succeeds.
	# Derivation: #20 AC "gem install ... works locally".
	def test_gem_install_into_isolated_home
		gem_file = build_gem
		Dir.mktmpdir do |gem_home|
			_stdout, stderr, status = Open3.capture3(
				'gem', 'install', '--install-dir', gem_home, gem_file, '--no-document'
			)
			assert status.success?, "gem install failed: #{stderr}"
			assert Dir.glob("#{gem_home}/gems/dmud-*").any?
		end
	ensure
		Dir.glob('dmud-*.gem').each { |f| File.delete(f) }
	end

	# TC-1502-109 (MIGRATED per Legacy Test Migration Inventory):
	# OLD: `require 'dmud'; puts DMUDObject.new.id`
	# NEW (superseded by TC-1697-007): uses DMUD::DMUDObject.new.id and
	#      additionally verifies DMUD::Realm loads from the installed gem
	#      with zero top-level constant leakage (AC-1, Q5).
	# Derivation: #32 AC-1 + packaging seam.
	def test_require_from_outside_repo
		gem_file = build_gem
		Dir.mktmpdir do |gem_home|
			install_gem(gem_file, gem_home)
			Dir.mktmpdir do |cwd|
				env = { 'GEM_HOME' => gem_home, 'GEM_PATH' => gem_home }
				stdout, stderr, status = Open3.capture3(
					env, 'ruby', '-e',
					"require 'dmud'; " \
					"raise 'top-level Realm leak' if Object.const_defined?(:Realm, false); " \
					"puts DMUD::DMUDObject.new.id; puts DMUD::Realm.new(name: 'Pkg').class.name",
					chdir: cwd
				)
				assert status.success?, "require failed: #{stderr}"
				assert_match(/\A[0-9a-f-]{36}\n/, stdout)
				assert_includes stdout, 'DMUD::Realm'
			end
		end
	ensure
		Dir.glob('dmud-*.gem').each { |f| File.delete(f) }
	end

	# TC-1502-110: running the example world from outside the repo via the
	# installed gem.
	# Derivation: #20 AC + #8 + Conventions "Location:"-line assertion; the
	# Milestone 1 world spawns in the Game Lobby and "move foyer" reaches
	# the Foyer through the one-way Front Door (#13).
	def test_example_world_from_outside_repo
		gem_file = build_gem
		Dir.mktmpdir do |gem_home|
			install_gem(gem_file, gem_home)
			Dir.mktmpdir do |cwd|
				example_path = File.expand_path(example_world_path)
				env = { 'GEM_HOME' => gem_home, 'GEM_PATH' => gem_home }
				stdout, stderr, status = Open3.capture3(
					env, 'ruby', example_path,
					stdin_data: "move foyer\n",
					chdir: cwd
				)
				assert status.success?, "example world failed: #{stderr}"
				assert_includes stdout.lines.map(&:strip), 'Location: Foyer'
			end
		end
	ensure
		Dir.glob('dmud-*.gem').each { |f| File.delete(f) }
	end

	# TC-1697-102 (also carries Unchanged TC-1502-111): gemspec dependency
	# and file-list accuracy — spec.files includes the new
	# lib/dmud/realm.rb, bare requires are declared as runtime deps,
	# reline is used directly, and zero readline references exist.
	# Derivation: Unchanged TC-1502-111/112 + Step 2 Design §1 (realm.rb).
	def test_gemspec_deps_match_requires
		spec = Gem::Specification.load('dmud.gemspec')
		assert_includes spec.files, 'lib/dmud/realm.rb',
			'spec.files should ship the new lib/dmud/realm.rb'
		declared = spec.runtime_dependencies.map(&:name)
		stdlib_allowlist = %w[securerandom]
		required = Dir.glob('lib/**/*.rb').flat_map do |path|
			File.readlines(path).select { |line| line =~ /^\s*require\s+['"]/ }.flat_map do |line|
				line.scan(/require\s+['"]([^'"]+)['"]/).flatten
			end
		end.uniq - stdlib_allowlist
		required.each do |name|
			assert_includes declared, name, "#{name} is required but not declared in gemspec"
		end
	end

	# TC-1697-102 (continued, Unchanged TC-1502-112): code requires reline
	# and calls Reline.readline directly; readline/Readline absent.
	# Derivation: RULING #10 verbatim.
	def test_reline_usage_no_readline
		lib_and_examples = Dir.glob('lib/**/*.rb') + Dir.glob('examples/**/*.rb')
		lib_and_examples.each do |path|
			content = File.read(path)
			refute_match(/require\s+['"]readline['"]/, content, "#{path} should not require readline")
			refute_match(/\bReadline\b/, content, "#{path} should not reference Readline")
		end
		player_content = File.read('lib/dmud/player.rb')
		assert_match(/require\s+['"]reline['"]/, player_content)
		assert_match(/Reline\.readline/, player_content)
	end

	private

	def build_gem
		_stdout, stderr, status = Open3.capture3('gem', 'build', 'dmud.gemspec')
		assert status.success?, "gem build failed: #{stderr}"
		Dir.glob('dmud-*.gem').first
	end

	def install_gem(gem_file, gem_home)
		_stdout, stderr, status = Open3.capture3(
			'gem', 'install', '--install-dir', gem_home, gem_file, '--no-document'
		)
		assert status.success?, "gem install failed: #{stderr}"
	end
end