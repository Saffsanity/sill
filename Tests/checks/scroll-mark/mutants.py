"""The scroll's direction mark's mutants (issue #334): each must compile and make scroll-mark/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/ScrollMark.swift"; D = "Sources/StreamProtocol/ScrollDirection.swift"; I = "Sources/StreamProtocol/Input.swift"
FOLLOWS = "-> Bool { phased && reversed != true }"
M = [
    ("no event marked (0.7.0's)", F, FOLLOWS, "-> Bool { false }"),
    ("a wheel marked too", F, FOLLOWS, "-> Bool { reversed != true }"),
    ("Reverse Scrolling not heard", F, FOLLOWS, "-> Bool { phased }"),
    ("a device that says nothing taken for a reversed one", F, FOLLOWS, "-> Bool { phased && reversed == false }"),
    ("the mark turned around", F, "value: follows ? 1 : 0)", "value: follows ? 0 : 1)"),
    ("the mark never taken off", F, "event.setIntegerValueField(field, value: follows ? 1 : 0)", "if follows { event.setIntegerValueField(field, value: 1) }"),
    ("the field beside it", F, "CGEventField(rawValue: 137)!", "CGEventField(rawValue: 138)!"),
    ("a mark that is there not read", F, "-> Bool { event.getIntegerValueField(field) != 0 }", "-> Bool { event.getIntegerValueField(field) > 1 }"),
    ("the device never says it turned a scroll", D, "-> Bool? { factor < 0 ? true : nil }", "-> Bool? { nil }"),
    ("the device says it of every scroll", D, "-> Bool? { factor < 0 ? true : nil }", "-> Bool? { true }"),
    ("the device says it did not", D, "-> Bool? { factor < 0 ? true : nil }", "-> Bool? { factor < 0 }"),
    ("a scroll says it was turned around unless told otherwise", I, "reversed: Bool? = nil)", "reversed: Bool? = true)"),
]
sys.exit(0 if module.mutate("scroll-mark", M, sys.argv[1]) else 1)
