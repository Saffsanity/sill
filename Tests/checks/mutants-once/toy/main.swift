import Foundation
var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("FAIL: \(what)") } }
check(Toy.limit == 10, "the limit")
check(Toy.double(4) == 8, "double")
check(Toy.double(4, times: 3) == 12, "three times")
check(Toy.firstOver([1, 5, 9], 3) == 5, "the first over")
check(Toy.sum(to: 4) == 10, "the sum")
check(Toy.clamp(40) == 10 && Toy.clamp(4) == 4, "clamped")
check(Toy().grade.rawValue == "high", "the grade's word")
print(failed == 0 ? "toy: all passed" : "toy: \(failed) failed")
exit(failed == 0 ? 0 : 1)
