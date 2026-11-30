# Proves the automated test framework (GUT) runs.
extends GutTest


func test_arithmetic() -> void:
	assert_eq(2 + 2, 4)
