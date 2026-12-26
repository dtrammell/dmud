###
# Tests for Gate#connection_label, #to_s, and #inspect (#7, RULING #4/5),
# migrated to the Milestone 1 DMUD::* namespace (Q5) — SE run #1697
# Step 5 Unit 1B.
###

require_relative 'test_helper'

class GateLabelTest < DMUDTestCase
	# TC-1502-090: connection_label for a plain two-sided visible gate.
	# Derivation: RULING #4 first bullet, verbatim.
	def test_connection_label_two_visible
		gate, _foyer, _hall = two_area_gate
		assert_equal 'Foyer <> Grand Hall', gate.connection_label
	end

	# TC-1502-091: connection_label marks a hidden side.
	# Derivation: RULING #4 second bullet, verbatim; the hidden marker is
	# driven by the endpoint's visible: flag (#13).
	def test_connection_label_hidden_side
		_realm, region = scaffold
		foyer = DMUD::Area.new(name: 'Foyer', region: region)
		secret = DMUD::Area.new(name: 'Secret Room', region: region)
		gate = DMUD::Gate.new(name: 'Test Gate')
		foyer.add_gate(gate)
		secret.add_gate(gate, visible: false)
		assert_equal 'Foyer <> Secret Room (hidden)', gate.connection_label
	end

	# TC-1502-092: connection_label for a one-area loop gate.
	# Derivation: RULING #4 third bullet, verbatim.
	def test_connection_label_loop
		_realm, region = scaffold
		foyer = DMUD::Area.new(name: 'Foyer', region: region)
		gate = DMUD::Gate.new(name: 'Test Gate')
		foyer.add_gate(gate)
		assert_equal 'Foyer (loop)', gate.connection_label
	end

	# TC-1502-093: connection_label for a zero-area gate.
	# Derivation: RULING #4 fourth bullet, verbatim.
	def test_connection_label_no_areas
		gate = DMUD::Gate.new(name: 'Test Gate')
		assert_equal '(no areas)', gate.connection_label
	end

	# TC-1502-094: connection_label updates when a second area is added.
	# Derivation: required coverage + RULING #4.
	def test_connection_label_updates_on_second_area
		_realm, region = scaffold
		gate = DMUD::Gate.new(name: 'Test Gate')
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_a.add_gate(gate)
		label1 = gate.connection_label
		area_b = DMUD::Area.new(name: 'B', region: region)
		area_b.add_gate(gate)
		label2 = gate.connection_label
		assert_equal 'A (loop)', label1
		assert_equal 'A <> B', label2
	end

	# TC-1502-095: Gate#to_s format.
	# Derivation: RULING #5 first bullet, verbatim.
	def test_gate_to_s
		gate, _foyer, _hall = two_area_gate
		assert_equal 'Test Gate [Foyer <> Grand Hall]', gate.to_s
	end

	# TC-1502-096 (MIGRATED per Legacy Test Migration Inventory):
	# OLD: "#<Gate id=%s name=%s connections=%s>"
	# NEW (superseded by TC-1697-069): the class prefix is namespaced under
	#      module DMUD (Q5) — "#<DMUD::Gate id=%s name=%s connections=%s>".
	# Derivation: #32 Step 2 Design §2 verbatim.
	def test_gate_inspect
		gate, _foyer, _hall = two_area_gate
		expected = "#<DMUD::Gate id=%s name=Test Gate connections=Foyer <> Grand Hall>" % gate.id
		assert_equal expected, gate.inspect
	end

	# TC-1502-097: $DEBUG traversal lines include connection info.
	# Derivation: #21 AC (cross-reference from TC-089).
	def test_debug_lines_include_connection_info
		# Covered by TraversalTest#test_debug_traversal_lines_include_connection_info.
		pass
	end

	# TC-1502-098: connection_label/to_s/inspect are idempotent derivations.
	# Derivation: "derived, not stored" framing.
	def test_label_derivations_idempotent
		gate, _foyer, _hall = two_area_gate
		assert_equal 'Foyer <> Grand Hall', gate.connection_label
		assert_equal 'Foyer <> Grand Hall', gate.connection_label
		assert_equal 'Test Gate [Foyer <> Grand Hall]', gate.to_s
		assert_equal 'Test Gate [Foyer <> Grand Hall]', gate.to_s
	end

	private

	def two_area_gate
		_realm, region = scaffold
		foyer = DMUD::Area.new(name: 'Foyer', region: region)
		hall = DMUD::Area.new(name: 'Grand Hall', region: region)
		gate = DMUD::Gate.new(name: 'Test Gate')
		foyer.add_gate(gate)
		hall.add_gate(gate)
		[gate, foyer, hall]
	end
end