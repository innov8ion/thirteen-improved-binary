module

public import ThirteenImprovedBinary
public import ThirteenImprovedBinary.Certificates.Code16d4
public import ThirteenImprovedBinary.Certificates.Code20d4
public import ThirteenImprovedBinary.Certificates.Code25d4
public import ThirteenImprovedBinary.Certificates.Code29d4
public import ThirteenImprovedBinary.Certificates.Code29d6
public import ThirteenImprovedBinary.Certificates.Code36d4
public import ThirteenImprovedBinary.Certificates.Code38d4
public import ThirteenImprovedBinary.Certificates.Code39d4
public import ThirteenImprovedBinary.Certificates.Code44d4
public import ThirteenImprovedBinary.Certificates.Code54d4
public import ThirteenImprovedBinary.Certificates.Code55d4
public import ThirteenImprovedBinary.Certificates.Code60d4
public import ThirteenImprovedBinary.Certificates.Code62d4

public section

namespace ThirteenImprovedBinary

/-- The lower bound `A(16, 4, 7) ≥ 841` from Table 1. -/
theorem code16d4 : HasCode 16 4 7 841 := by
  exact Certificates.Code16d4.bound

/-- The lower bound `A(20, 4, 5) ≥ 876` from Table 1. -/
theorem code20d4 : HasCode 20 4 5 876 := by
  exact Certificates.Code20d4.bound

/-- The lower bound `A(25, 4, 6) ≥ 7800` from Table 1. -/
theorem code25d4 : HasCode 25 4 6 7800 := by
  exact Certificates.Code25d4.bound

/-- The lower bound `A(29, 4, 5) ≥ 4491` from Table 1. -/
theorem code29d4 : HasCode 29 4 5 4491 := by
  exact Certificates.Code29d4.bound

/-- The lower bound `A(29, 6, 5) ≥ 333` from Table 1. -/
theorem code29d6 : HasCode 29 6 5 333 := by
  exact Certificates.Code29d6.bound

/-- The lower bound `A(36, 4, 5) ≥ 11207` from Table 1. -/
theorem code36d4 : HasCode 36 4 5 11207 := by
  exact Certificates.Code36d4.bound

/-- The lower bound `A(38, 4, 5) ≥ 13737` from Table 1. -/
theorem code38d4 : HasCode 38 4 5 13737 := by
  exact Certificates.Code38d4.bound

/-- The lower bound `A(39, 4, 5) ≥ 15618` from Table 1. -/
theorem code39d4 : HasCode 39 4 5 15618 := by
  exact Certificates.Code39d4.bound

/-- The lower bound `A(44, 4, 5) ≥ 25585` from Table 1. -/
theorem code44d4 : HasCode 44 4 5 25585 := by
  exact Certificates.Code44d4.bound

/-- The lower bound `A(54, 4, 5) ≥ 60632` from Table 1. -/
theorem code54d4 : HasCode 54 4 5 60632 := by
  exact Certificates.Code54d4.bound

/-- The lower bound `A(55, 4, 5) ≥ 66144` from Table 1. -/
theorem code55d4 : HasCode 55 4 5 66144 := by
  exact Certificates.Code55d4.bound

/-- The lower bound `A(60, 4, 5) ≥ 94105` from Table 1. -/
theorem code60d4 : HasCode 60 4 5 94105 := by
  exact Certificates.Code60d4.bound

/-- The lower bound `A(62, 4, 5) ≥ 107360` from Table 1. -/
theorem code62d4 : HasCode 62 4 5 107360 := by
  exact Certificates.Code62d4.bound

end ThirteenImprovedBinary
