import EwahProof.Encoding

/-! Operations that change the last word, or every word: streamed results,
`setSizeInBitsWithinLastWord`, `setSizeInBits`, `not`, and `set(i)` past the end. -/

namespace Ewah
variable {W : Nat}

/-! ### Sizes -/

theorem totalWords_partial (L : Limits W) {size : Nat} (h : size % W ≠ 0) :
    totalWords W size = size / W + 1 := by
  have hw := L.width
  have h1 := Nat.div_add_mod size W
  have h2 := Nat.mod_lt size (show W > 0 by omega)
  have h3 : (size % W - 1) / W = 0 := Nat.div_eq_of_lt (by omega)
  rw [totalWords, show size + W - 1 = W * (size / W) + (size % W - 1 + W) by omega,
    Nat.mul_add_div (by omega), Nat.add_div_right _ (by omega), h3]

theorem totalWords_full (L : Limits W) {size : Nat} (h : size % W = 0) :
    totalWords W size = size / W := by
  have hw := L.width
  have h1 := Nat.div_add_mod size W
  have h3 : (W - 1) / W = 0 := Nat.div_eq_of_lt (by omega)
  rw [totalWords, show size + W - 1 = W * (size / W) + (W - 1) by omega,
    Nat.mul_add_div (by omega), h3, Nat.add_zero]

theorem totalWords_succ (L : Limits W) (i : Nat) : totalWords W (i + 1) = i / W + 1 := by
  have := L.width
  rw [totalWords, show i + 1 + W - 1 = i + W by omega, Nat.add_div_right _ (by omega)]

/-- Quotient and remainder of a sum of whole words and a few bits. -/
theorem divmod (L : Limits W) (q r : Nat) (hr : r < W) :
    (W * q + r) / W = q ∧ (W * q + r) % W = r := by
  have := L.width
  rw [Nat.mul_add_div (by omega), Nat.div_eq_of_lt hr, Nat.mul_add_mod, Nat.mod_eq_of_lt hr]
  simp

/-- Comparing positions word by word. -/
theorem lt_iff_words (L : Limits W) (i n : Nat) :
    i < n ↔ i / W < n / W ∨ (i / W = n / W ∧ i % W < n % W) := by
  have hw := L.width
  have h1 := Nat.div_add_mod i W
  have h2 := Nat.div_add_mod n W
  have h3 := Nat.mod_lt i (show W > 0 by omega)
  have h4 := Nat.mod_lt n (show W > 0 by omega)
  constructor
  · intro h
    have := Nat.div_le_div_right (c := W) (Nat.le_of_lt h)
    by_cases e : i / W = n / W
    · rw [e] at h1; right; omega
    · left; omega
  · rintro (h | ⟨h, h'⟩)
    · have := Nat.mul_le_mul_left W (show i / W + 1 ≤ n / W by omega)
      rw [Nat.mul_add] at this; omega
    · rw [h] at h1; omega

/-! ### Building canonical bitmaps -/

theorem canonical_full {L : Limits W} {q : Buf W} {size : Nat} (hs : size % W = 0) (h : q.Shape L)
    (g : Good q.items) (l : q.items.length = size / W) : (Bitmap.mk size q).Canonical L :=
  ⟨h, q.items, [], by simp, g, l, by simp [hs]⟩

theorem canonical_partial {L : Limits W} {p : Buf W} {size : Nat} {w : BitVec W} (hs : size % W ≠ 0)
    (h : p.Shape L) (g : Good p.items) (l : p.items.length = size / W)
    (m : w &&& tailMask W size = w) : (Bitmap.mk size (insertLiteralWord L p w)).Canonical L :=
  ⟨shape_insertLiteralWord h w, p.items, _, items_insertLiteralWord L p w, g, l,
    by rw [ite_eq_right hs]; exact ⟨w, rfl, m⟩⟩

/-- A new bitmap is canonical. -/
theorem empty_canonical (L : Limits W) : (Bitmap.mk 0 emptyBuf).Canonical L :=
  canonical_full (by simp) (shape_empty L) (by intro x hx; simp at hx) (by simp)

theorem good_append {S T : List (Item W)} (hS : Good S) (hT : Good T) : Good (S ++ T) := by
  intro x hx; rcases List.mem_append.1 hx with h | h
  · exact hS x h
  · exact hT x h

theorem good_word (w : BitVec W) : Good [(w, !clean w)] := by intro x hx; simp at hx; simp [hx]

theorem good_run (v : Bool) (n : Nat) : Good (List.replicate n ((fill v, false) : Item W)) := by
  intro x hx; rw [List.eq_of_mem_replicate hx]; simp

/-- The last, partial word of a canonical bitmap. -/
theorem canonical_last {L : Limits W} {b : Bitmap W} (h : b.Canonical L) (hs : b.size % W ≠ 0) :
    ∃ p w, p.Shape L ∧ Good p.items ∧ p.items.length = b.size / W ∧ w &&& tailMask W b.size = w ∧
      b.buf = insertLiteralWord L p w := by
  obtain ⟨sh, T, t, e, g, l, ht⟩ := h
  rw [ite_eq_right hs] at ht
  obtain ⟨w, rfl, m⟩ := ht
  obtain ⟨p, hp, rfl, -, ep⟩ := shape_snoc sh e
  exact ⟨p, w, hp, g, l, m, by rw [ep, addItem_lit]⟩

theorem canonical_items {L : Limits W} {b : Bitmap W} (h : b.Canonical L) (hs : b.size % W = 0) :
    Good b.buf.items ∧ b.buf.items.length = b.size / W := by
  obtain ⟨-, T, t, e, g, l, ht⟩ := h
  rw [ite_eq_left hs] at ht
  subst ht
  rw [e, List.append_nil]; exact ⟨g, l⟩

/-! ### The last word -/

theorem getLast_insertLiteral (L : Limits W) (p : Buf W) (w : BitVec W) :
    (insertLiteralWord L p w).cur.lits.getLast? = some w := by
  simp only [insertLiteralWord]; split <;> simp [Buf.push]

theorem lits_insertLiteral_ne (L : Limits W) (p : Buf W) (w : BitVec W) :
    (insertLiteralWord L p w).cur.lits ≠ [] := by
  intro h; have := getLast_insertLiteral L p w; simp [h] at this

theorem mapLast_insertLiteral (L : Limits W) (p : Buf W) (w : BitVec W) (f : BitVec W → BitVec W) :
    (insertLiteralWord L p w).mapLast f = insertLiteralWord L p (f w) := by
  simp only [Buf.mapLast, getLast_insertLiteral]
  simp only [insertLiteralWord]; split <;> simp [Buf.push]

theorem lits_insertEmpty (L : Limits W) (p : Buf W) (v : Bool) :
    (insertEmptyWord L p v).cur.lits = [] := by
  obtain ⟨ps, ⟨bit, run, lits⟩⟩ := p
  rw [insertEmptyWord_eq]; split <;> rfl

/-- Replacing the last literal by a clean word is the same as never having added it. -/
theorem insertEmpty_dropLit (L : Limits W) (p : Buf W) (w : BitVec W) (v : Bool) :
    insertEmptyWord L (insertLiteralWord L p w).dropLit v = insertEmptyWord L p v := by
  have h1 := L.litPos
  have h2 := L.runPos
  obtain ⟨ps, ⟨bit, run, lits⟩⟩ := p
  rw [insertLiteralWord_eq]
  split
  · rename_i h
    have hl : lits ≠ [] := by intro e; simp [e] at h; omega
    simp [Buf.dropLit, insertEmptyWord_eq, hl, h2]
  · simp [Buf.dropLit]

/-- `packLastLiteralWord` turns a last literal into what `addWord` would have written. -/
theorem packLast_insertLiteral (L : Limits W) (p : Buf W) (w : BitVec W) :
    packLastLiteralWord L (insertLiteralWord L p w) = addItem L p (w, !clean w) := by
  simp only [packLastLiteralWord, getLast_insertLiteral]
  split
  · rename_i h; rw [insertEmpty_dropLit]; simp [addItem, h]
  · rename_i h; simp [addItem, h]

theorem packLast_insertEmpty (L : Limits W) (p : Buf W) (v : Bool) :
    packLastLiteralWord L (insertEmptyWord L p v) = insertEmptyWord L p v := by
  simp [packLastLiteralWord, lits_insertEmpty]

/-- `lastEmptyWordToLiteral` takes back the last clean word and adds a literal instead. -/
theorem lastEmpty_insertEmpty {L : Limits W} {p : Buf W} (h : p.Shape L) (v : Bool) (M : BitVec W) :
    lastEmptyWordToLiteral L (insertEmptyWord L p v) M = insertLiteralWord L p (if v then M else 0#W) := by
  obtain ⟨ps, ⟨bit, run, lits⟩⟩ := p
  rw [insertEmptyWord_eq]
  split
  · rename_i hc
    obtain ⟨rfl, h2, -⟩ := hc
    by_cases hr : run = 0
    · subst hr
      cases ps with
      | nil =>
        have : bit = false := (ShapeFrom.ok h).2.2 rfl
        subst this
        simp [lastEmptyWordToLiteral, emptyBuf]
      | cons m ms => exact absurd rfl (h.2.1.1 rfl).1
    · have hb : bit = v := h2.resolve_left hr
      subst hb
      simp [lastEmptyWordToLiteral, show run + 1 > 1 by omega]
  · simp [lastEmptyWordToLiteral]

theorem fill_and (v : Bool) (M : BitVec W) : fill v &&& M = if v then M else 0#W := by
  cases v <;> simp [fill]

/-- Cutting the last word, whether it is a literal or in a run. -/
theorem cut_last {L : Limits W} {b : Buf W} (h : b.Shape L) {T : List (Item W)} {x : Item W}
    (e : b.items = T ++ [x]) (M : BitVec W) : ∃ p, p.Shape L ∧ p.items = T ∧
      (if b.cur.lits ≠ [] then b.mapLast (· &&& M) else lastEmptyWordToLiteral L b M) =
        insertLiteralWord L p (x.1 &&& M) ∧
      packLastLiteralWord L b = addItem L p (x.1, !clean x.1) := by
  obtain ⟨p, hp, hT, hv, rfl⟩ := shape_snoc h e
  refine ⟨p, hp, hT, ?_⟩
  obtain ⟨w, _ | _⟩ := x
  · obtain ⟨v, rfl⟩ : ∃ v, w = fill v := ⟨_, clean_eq_fill (hv rfl)⟩
    rw [addItem_fill, packLast_insertEmpty, lits_insertEmpty]
    simp only [ne_eq, not_true_eq_false, ite_false, clean_fill, Bool.not_true]
    rw [lastEmpty_insertEmpty hp, fill_and, addItem_fill]
    exact ⟨rfl, rfl⟩
  · rw [addItem_lit, ite_eq_left (lits_insertLiteral_ne L p w), mapLast_insertLiteral,
      packLast_insertLiteral]
    exact ⟨rfl, rfl⟩

/-- `setSizeInBitsWithinLastWord` gives a canonical bitmap when all words but the last are
packed, and keeps the bits. -/
theorem within_canonical {L : Limits W} {b : Bitmap W} (h : b.buf.Shape L) {T : List (Item W)}
    {x : Item W} (e : b.buf.items = T ++ [x]) (g : Good T) {size : Nat}
    (hl : T.length + 1 = totalWords W size) :
    (setSizeInBitsWithinLastWord L b size).Canonical L ∧
    ∀ i < size, (setSizeInBitsWithinLastWord L b size).get i = b.get i := by
  obtain ⟨p, hp, rfl, e1, e2⟩ := cut_last h e (tailMask W size)
  by_cases hs : size % W = 0
  · rw [totalWords_full L hs] at hl
    have hi : (addItem L p (x.1, !clean x.1)).items = p.items ++ [(x.1, !clean x.1)] :=
      items_addItem L p (valid_good _)
    simp only [setSizeInBitsWithinLastWord, hs, ite_true, e2]
    refine ⟨canonical_full hs (shape_addItem hp _) (by rw [hi]; exact good_append g (good_word _))
      (by rw [hi]; simpa using hl), fun i hi' => ?_⟩
    simp only [Bitmap.get, hi, e]
    have := (lt_iff_words L i size).1 hi'
    by_cases hq : i / W = p.items.length
    · rw [bitAt_right hq, bitAt_right hq]
    · rw [bitAt_left (by omega), bitAt_left (by omega)]
  · rw [totalWords_partial L hs] at hl
    simp only [setSizeInBitsWithinLastWord, hs, ite_false, e1]
    refine ⟨canonical_partial hs hp g (by omega) (mask_idem _ _), fun i hi' => ?_⟩
    simp only [Bitmap.get, items_insertLiteralWord, e]
    have := (lt_iff_words L i size).1 hi'
    by_cases hq : i / W = p.items.length
    · rw [bitAt_right hq, bitAt_right hq]
      simp [getLsbD_tailMask L, show i % W < size % W by omega]
    · rw [bitAt_left (by omega), bitAt_left (by omega)]

/-! ### Streamed results -/

/-- Buffers written by the main loops of `and`, `or`, `xor`, `andNot`, `shift`, `threshold` and
the buffered aggregations: they only use these methods. The blocks come from canonical bitmaps
(see `canonical_block`); they may have been negated. -/
inductive Streamed (L : Limits W) : Buf W → Prop
  | empty : Streamed L emptyBuf
  | word {b} (w : BitVec W) : Streamed L b → Streamed L (addWord L b w)
  | run {b} (v : Bool) (n : Nat) : Streamed L b → Streamed L (addStreamOfEmptyWords L b v n)
  | block {b} (ws : List (BitVec W)) (h : ∀ w ∈ ws.dropLast, clean w = false) :
      Streamed L b → Streamed L (writeLiteralWords L b ws)
  /-- A block that is not at the end of its buffer (see `canonical_inner_block`). -/
  | inner {b} (ws : List (BitVec W)) (h : ∀ w ∈ ws, clean w = false) :
      Streamed L b → Streamed L (addStreamOfLiteralWords L b ws)

theorem Streamed.packed {L : Limits W} {b : Buf W} (h : Streamed L b) : b.Shape L ∧ Good b.items := by
  induction h with
  | empty => exact ⟨shape_empty L, by intro x hx; simp at hx⟩
  | word w _ ih =>
    rw [addWord_eq, items_addItem L _ (valid_good w)]
    exact ⟨shape_addItem ih.1 _, good_append ih.2 (good_word w)⟩
  | run v n _ ih =>
    rw [addStreamOfEmptyWords_eq, items_addItems L _ (valid_run v n)]
    exact ⟨shape_addItems ih.1 _, good_append ih.2 (good_run v n)⟩
  | block ws h _ ih =>
    have hg : Good (ws.map fun w => (w, !clean w)) := by
      intro x hx; simp at hx; obtain ⟨_, _, rfl⟩ := hx; rfl
    have hv : ∀ x ∈ ws.map fun w => (w, !clean w), Valid x := by
      intro x hx; simp at hx; obtain ⟨w, _, rfl⟩ := hx; exact valid_good w
    rw [writeLiteralWords_eq L _ ws h, items_addItems L _ hv]
    exact ⟨shape_addItems ih.1 _, good_append ih.2 hg⟩
  | inner ws h _ ih =>
    have hg : Good (ws.map (·, true)) := by
      intro x hx; simp at hx; obtain ⟨w, hw, rfl⟩ := hx; simp [h w hw]
    rw [addStreamOfLiteralWords_eq, items_addItems L _ (valid_lits ws)]
    exact ⟨shape_addItems ih.1 _, good_append ih.2 hg⟩

/-- Negating a block does not create 0 or ~0 words. -/
theorem clean_not (w : BitVec W) : clean (~~~w) = clean w := by
  have h1 : (~~~w = 0#W) ↔ w = BitVec.allOnes W := by
    constructor <;> intro h
    · have := congrArg (~~~ ·) h; simpa using this
    · subst h; simp
  have h2 : (~~~w = BitVec.allOnes W) ↔ w = 0#W := by
    constructor <;> intro h
    · have := congrArg (~~~ ·) h; simpa using this
    · subst h; simp
  simp only [clean, h1, h2]; exact Bool.or_comm _ _

/-- **Streamed operations give canonical bitmaps**: `and`, `or`, `xor`, `andNot`, `shift` and the
buffered aggregations end with `setSizeInBitsWithinLastWord`. No bit changes at that point. -/
theorem streamed_canonical {L : Limits W} {b : Bitmap W} (h : Streamed L b.buf) {size : Nat}
    (hl : b.buf.items.length = totalWords W size) :
    (setSizeInBitsWithinLastWord L b size).Canonical L ∧
    ∀ i < size, (setSizeInBitsWithinLastWord L b size).get i = b.get i := by
  obtain ⟨sh, g⟩ := h.packed
  rcases List.eq_nil_or_concat b.buf.items with e | ⟨T, x, e⟩
  · rw [e] at hl
    have hs : size % W = 0 := Classical.byContradiction fun hs => by
      rw [totalWords_partial L hs] at hl; simp at hl
    have hb : b.buf = emptyBuf := shape_unique sh (shape_empty L) e
    have : setSizeInBitsWithinLastWord L b size = ⟨size, emptyBuf⟩ := by
      simp [setSizeInBitsWithinLastWord, hs, hb, packLastLiteralWord, emptyBuf]
    rw [this]
    refine ⟨canonical_full hs (shape_empty L) (by intro x hx; simp at hx) ?_, ?_⟩
    · rw [← totalWords_full L hs, ← hl]; rfl
    · intro i _; simp [Bitmap.get, hb]
  · rw [List.concat_eq_append] at e
    exact within_canonical sh e (fun y hy => g y (by rw [e]; simp [hy])) (by rw [← hl, e]; simp)

/-- `threshold` does not set a size: its result is a whole number of words. -/
theorem streamed_whole {L : Limits W} {b : Buf W} (h : Streamed L b) :
    (Bitmap.mk (W * b.items.length) b).Canonical L := by
  have hd := divmod L b.items.length 0 (by have := L.width; omega)
  exact canonical_full hd.2 h.packed.1 h.packed.2 hd.1.symm

/-- **`setSizeInBitsWithinLastWord` keeps the canonical form**, growing or shrinking. -/
theorem setSizeInBitsWithinLastWord_canonical {L : Limits W} {b : Bitmap W} (h : b.Canonical L)
    {size : Nat} (hl : totalWords W b.size = totalWords W size) :
    (setSizeInBitsWithinLastWord L b size).Canonical L ∧
    ∀ i < size, (setSizeInBitsWithinLastWord L b size).get i = b.get i := by
  have ⟨sh, T, t, e, g, l, ht⟩ := h
  by_cases hs : b.size % W = 0
  · rw [ite_eq_left hs] at ht; subst ht
    rw [List.append_nil] at e; subst e
    rw [totalWords_full L hs] at hl
    rcases List.eq_nil_or_concat b.buf.items with e | ⟨S, x, e⟩
    · have hb : b.buf = emptyBuf := shape_unique sh (shape_empty L) e
      exact streamed_canonical (hb ▸ .empty) (by rw [← hl, l])
    · rw [List.concat_eq_append] at e
      exact within_canonical sh e (fun y hy => g y (by rw [e]; simp [hy]))
        (by rw [← hl, ← l, e]; simp)
  · rw [ite_eq_right hs] at ht
    obtain ⟨w, rfl, -⟩ := ht
    exact within_canonical sh e g (by rw [← hl, totalWords_partial L hs, l])

/-! ### `setSizeInBits` -/

theorem fillLastWord_canonical {L : Limits W} {b : Bitmap W} (h : b.Canonical L) {size : Nat}
    (hlt : b.size < size) (v : Bool) :
    (fillLastWord L b size v).Canonical L ∧ b.size ≤ (fillLastWord L b size v).size ∧
    (fillLastWord L b size v).size ≤ size ∧
    ((fillLastWord L b size v).size % W = 0 ∨ (fillLastWord L b size v).size = size) ∧
    ∀ i < (fillLastWord L b size v).size,
      (fillLastWord L b size v).get i = if i < b.size then b.get i else v := by
  have hW := L.width
  by_cases hs : b.size % W = 0
  · have : fillLastWord L b size v = b := by simp [fillLastWord, hs]
    rw [this]
    exact ⟨h, Nat.le_refl _, by omega, .inl hs, fun i hi => by simp [hi]⟩
  · obtain ⟨p, w, hp, g, l, m, e⟩ := canonical_last h hs
    obtain ⟨s, buf⟩ := b
    simp only at *
    subst e
    have hu := Nat.mod_lt s (show W > 0 by omega)
    have hdm := Nat.div_add_mod s W
    generalize hn : min (W - s % W) (size - s) = n
    let z := if v then w ||| ((BitVec.allOnes W >>> (W - n)) <<< (s % W)) else w
    have hz : ∀ j < W, z.getLsbD j = (w.getLsbD j || (v && decide (s % W ≤ j ∧ j < s % W + n))) := by
      intro j hj
      cases v
      · simp [z]
      · simp only [z, ite_true, BitVec.getLsbD_or, BitVec.getLsbD_shiftLeft, BitVec.getLsbD_ushiftRight]
        cases w.getLsbD j
        · rw [Bool.eq_iff_iff]; simp [hj]; omega
        · simp
    have hc : fillLastWord L ⟨s, insertLiteralWord L p w⟩ size v =
        ⟨s + n, if (s + n) % W = 0 then addItem L p (z, !clean z) else insertLiteralWord L p z⟩ := by
      simp only [fillLastWord, hs, ite_false, lits_insertLiteral_ne, hn]
      cases v <;> simp [z, mapLast_insertLiteral, packLast_insertLiteral]
    have bits : ∀ i < s + n, ∀ tag : Bool, bitAt (p.items ++ [(z, tag)]) i =
        if i < s then bitAt (p.items ++ [(w, true)]) i else v := by
      intro i hi tag
      have h1 := Nat.div_add_mod i W
      have h2 := Nat.mod_lt i (show W > 0 by omega)
      have h3 := lt_iff_words L i s
      by_cases hq : i / W = p.items.length
      · rw [bitAt_right hq, bitAt_right hq, hz _ h2]
        rw [hq, l] at h1
        by_cases his : i < s
        · simp [his, show ¬ s % W ≤ i % W by omega]
        · rw [masked_bit L m (show s % W ≤ i % W by omega)]
          simp [his, show s % W ≤ i % W by omega, show i % W < s % W + n by omega]
      · have hlt' : i / W < p.items.length := by
          have : i < W * (s / W) + W := by omega
          have := (Nat.div_lt_iff_lt_mul (show 0 < W by omega)).2
            (show i < (s / W + 1) * W by rw [Nat.add_mul, Nat.mul_comm]; omega)
          omega
        rw [bitAt_left hlt', bitAt_left hlt', ite_eq_left (by omega)]
    have hi := items_addItem L p (valid_good z)
    rw [hc]
    by_cases hf : n = W - s % W
    · have hd := divmod L (s / W + 1) 0 (by omega)
      rw [show W * (s / W + 1) + 0 = s + n by rw [Nat.mul_add]; omega] at hd
      simp only [hd.2, ite_true]
      refine ⟨canonical_full hd.2 (shape_addItem hp _) (by rw [hi]; exact good_append g (good_word _))
        (by rw [hi, hd.1]; simp [l]), by omega, by omega, .inl trivial, fun i h' => ?_⟩
      simp only [Bitmap.get, hi, items_insertLiteralWord]; exact bits i h' _
    · have hd := divmod L (s / W) (s % W + n) (by omega)
      rw [show W * (s / W) + (s % W + n) = s + n by omega] at hd
      have hne : (s + n) % W ≠ 0 := by omega
      simp only [hne, ite_false]
      refine ⟨canonical_partial hne hp g (by omega) (mask_of_bits L fun j hj => ?_), by omega, by omega,
        .inr (by omega), fun i h' => ?_⟩
      · by_cases hjw : j < W
        · rw [hz j hjw, masked_bit L m (by omega)]; simp; omega
        · exact BitVec.getLsbD_of_ge _ _ (by omega)
      · simp only [Bitmap.get, items_insertLiteralWord]; exact bits i h' _

/-- **`setSizeInBits` keeps the canonical form**, and appends bits equal to `v`. -/
theorem setSizeInBits_canonical {L : Limits W} {b : Bitmap W} (h : b.Canonical L) {size : Nat}
    (hlt : b.size < size) (v : Bool) :
    (setSizeInBits L b size v).Canonical L ∧ (setSizeInBits L b size v).size = size ∧
    ∀ i < size, (setSizeInBits L b size v).get i = if i < b.size then b.get i else v := by
  have hW := L.width
  obtain ⟨hc, h1, h2, h3, h4⟩ := fillLastWord_canonical h hlt v
  simp only [setSizeInBits, Nat.not_le.2 hlt, ite_false]
  generalize fillLastWord L b size v = c at *
  obtain ⟨s, buf⟩ := c
  simp only at h1 h2 h3 h4 ⊢
  by_cases he : s = size
  · subst he
    simp only [Nat.sub_self, Nat.zero_mul, Nat.add_zero, Nat.lt_irrefl, ite_false,
      addStreamOfEmptyWords, ite_true]
    exact ⟨hc, trivial, h4⟩
  · have hs := h3.resolve_right he
    obtain ⟨g, l⟩ := canonical_items hc hs
    simp only at g l
    have hdm := Nat.div_add_mod s W
    have hdm' := Nat.div_add_mod size W
    have hle := Nat.div_le_div_right (c := W) h2
    generalize hq : size / W - s / W = q
    have hqm : s + q * W = W * (size / W) := by
      rw [← hq, Nat.mul_comm _ W, Nat.mul_sub]
      have := Nat.mul_le_mul_left W hle; omega
    have hd : (addStreamOfEmptyWords L buf v q).items = buf.items ++ List.replicate q (fill v, false) := by
      rw [addStreamOfEmptyWords_eq, items_addItems L _ (valid_run v q)]
    have hsh : (addStreamOfEmptyWords L buf v q).Shape L := by
      rw [addStreamOfEmptyWords_eq]; exact shape_addItems hc.1 _
    have hg : Good (addStreamOfEmptyWords L buf v q).items := by
      rw [hd]; exact good_append g (good_run v q)
    have hlen : (addStreamOfEmptyWords L buf v q).items.length = size / W := by rw [hd]; simp; omega
    have bits : ∀ i, i / W < size / W → bitAt (addStreamOfEmptyWords L buf v q).items i =
        if i < b.size then b.get i else v := by
      intro i hi
      have hiw := Nat.mod_lt i (show W > 0 by omega)
      rw [hd]
      by_cases hi2 : i < s
      · rw [bitAt_left (by have := (lt_iff_words L i s).1 hi2; omega)]; exact h4 i hi2
      · have : s / W ≤ i / W := Nat.div_le_div_right (by omega)
        rw [ite_eq_right (by omega)]
        simp only [bitAt, List.getD, List.map_append]
        rw [List.getElem?_append_right (by simp; omega)]
        simp [show i / W - buf.items.length < q by omega]
        cases v <;> simp [fill, hiw]
    by_cases hm : size % W = 0
    · rw [ite_eq_right (by omega)]
      exact ⟨canonical_full hm hsh hg hlen, trivial,
        fun i hi => bits i (by have := (lt_iff_words L i size).1 hi; omega)⟩
    · rw [ite_eq_left (by omega)]
      refine ⟨canonical_partial hm hsh hg hlen (by cases v <;> simp), trivial, fun i hi => ?_⟩
      simp only [Bitmap.get, items_insertLiteralWord]
      have hc := (lt_iff_words L i size).1 hi
      by_cases hq' : i / W = (addStreamOfEmptyWords L buf v q).items.length
      · rw [bitAt_right hq']
        have : ¬ i < b.size := by
          intro hx; have := (lt_iff_words L i s).1 (by omega); omega
        rw [ite_eq_right this]
        cases v <;> simp [getLsbD_tailMask L]; omega
      · rw [bitAt_left (by omega)]; exact bits i (by omega)

/-! ### `not` -/

theorem items_not (m : Marker W) : m.not.items = m.items.map fun x => (~~~x.1, x.2) := by
  obtain ⟨bit, run, lits⟩ := m
  by_cases h : run = 0
  · simp [Marker.items, Marker.not, h]
  · cases bit <;> simp [Marker.items, Marker.not, Nat.pos_of_ne_zero h, fill]

theorem itemsRev_not (ps : List (Marker W)) :
    itemsRev (ps.map Marker.not) = (itemsRev ps).map fun x => (~~~x.1, x.2) := by
  induction ps with
  | nil => rfl
  | cons m ms ih => simp [itemsRev, ih, items_not]

theorem ok_not {L : Limits W} {m : Marker W} (h : m.Ok L) : m.not.Ok L := by
  refine ⟨h.1, by simpa [Marker.not] using h.2.1, fun h0 => ?_⟩
  have h0 : m.run = 0 := h0
  simp [Marker.not, h0, h.2.2 h0]

theorem link_not {L : Limits W} {m n : Marker W} (h : Link L m n) : Link L m.not n.not := by
  refine ⟨fun h0 => by simpa [Marker.not] using h.1 h0, fun h0 hl => ?_⟩
  have h0 : 0 < n.run := h0
  have hl : m.lits = [] := by simpa [Marker.not] using hl
  obtain ⟨h1, h2⟩ := h.2 h0 hl
  refine ⟨h1, fun hb => h2 ?_⟩
  simpa [Marker.not, h0, h1] using hb

theorem shape_not {L : Limits W} {ps : List (Marker W)} {c : Marker W} (h : ShapeFrom L ps c) :
    ShapeFrom L (ps.map Marker.not) c.not := by
  induction ps generalizing c with
  | nil => exact ok_not h
  | cons m ms ih => exact ⟨ok_not h.1, link_not h.2.1, ih h.2.2⟩

theorem good_not {T : List (Item W)} (h : Good T) : Good (T.map fun x => (~~~x.1, x.2)) := by
  intro x hx; simp only [List.mem_map] at hx; obtain ⟨y, hy, rfl⟩ := hx; simp only [clean_not, h y hy]

theorem bitAt_not {T : List (Item W)} {i : Nat} (hW : 0 < W) (h : i / W < T.length) :
    bitAt (T.map fun x => (~~~x.1, x.2)) i = !bitAt T i := by
  simp [bitAt, List.getD, h, Nat.mod_lt _ hW]

/-- **`not` keeps the canonical form**, and negates every bit. -/
theorem not_canonical {L : Limits W} {b : Bitmap W} (h : b.Canonical L) :
    (not L b).Canonical L ∧ ∀ i < b.size, (not L b).get i = !b.get i := by
  have hW : 0 < W := by have := L.width; omega
  have ⟨sh, T, t, e, g, l, ht⟩ := h
  let c : Buf W := ⟨b.buf.prev.map Marker.not, b.buf.cur.not⟩
  have hc : c.Shape L := shape_not sh
  have hi : c.items = b.buf.items.map fun x => (~~~x.1, x.2) := by
    simp [c, Buf.items, itemsRev_not, items_not]
  by_cases hs : b.size % W = 0
  · rw [ite_eq_left hs] at ht; subst ht
    rw [List.append_nil] at e
    have hn : not L b = ⟨b.size, c⟩ := by simp [not, hs, c]
    rw [hn]
    refine ⟨canonical_full hs hc (by rw [hi, e]; exact good_not g) (by rw [hi, e]; simpa using l), ?_⟩
    intro i hlt
    have := (lt_iff_words L i b.size).1 hlt
    simp only [Bitmap.get, hi]
    exact bitAt_not hW (by rw [e]; omega)
  · rw [ite_eq_right hs] at ht
    obtain ⟨w, rfl, m⟩ := ht
    rw [e, List.map_append] at hi
    obtain ⟨p, hp, hpT, e1, -⟩ := cut_last hc hi (tailMask W b.size)
    have hn : not L b = ⟨b.size, insertLiteralWord L p (~~~w &&& tailMask W b.size)⟩ := by
      simp only [not, hs, ite_false]; exact congrArg _ e1
    rw [hn]
    refine ⟨canonical_partial hs hp (by rw [hpT]; exact good_not g) (by rw [hpT]; simpa using l)
      (mask_idem _ _), ?_⟩
    intro i hlt
    have := (lt_iff_words L i b.size).1 hlt
    simp only [Bitmap.get, items_insertLiteralWord, hpT, e]
    by_cases hq : i / W = T.length
    · rw [bitAt_right (by simpa using hq), bitAt_right hq]
      simp [getLsbD_tailMask L, show i % W < b.size % W by omega, Nat.mod_lt _ hW]
    · rw [bitAt_left (by simp; omega), bitAt_left (by omega), bitAt_not hW (by omega)]

/-! ### `set(i)` past the end -/

theorem getLsbD_bitWord (L : Limits W) (i j : Nat) :
    (bitWord W i).getLsbD j = decide (j = i % W) := by
  have hw := L.width
  have := Nat.mod_lt i (show W > 0 by omega)
  rw [Bool.eq_iff_iff]
  simp [bitWord, BitVec.getLsbD_shiftLeft, BitVec.getLsbD_one]; omega

theorem not_clean {w : BitVec W} {j k : Nat} (hk : k < W) (h1 : w.getLsbD j = true)
    (h0 : w.getLsbD k = false) : clean w = false := by
  simp only [clean, Bool.or_eq_false_iff, decide_eq_false_iff_not]
  constructor
  · rintro rfl; simp at h1
  · rintro rfl; simp [hk] at h0

/-- Some bit index other than `i % W`. -/
theorem other_bit (L : Limits W) (i : Nat) : ∃ k < W, k ≠ i % W := by
  have hw := L.width
  by_cases h : i % W = 0
  · exact ⟨1, hw, by omega⟩
  · exact ⟨0, by omega, by omega⟩

theorem clean_bitWord (L : Limits W) (i : Nat) : clean (bitWord W i) = false := by
  obtain ⟨k, hk, hne⟩ := other_bit L i
  exact not_clean (j := i % W) hk (by simp [getLsbD_bitWord L]) (by simp [getLsbD_bitWord L, hne])

theorem succ_mod (L : Limits W) (i : Nat) :
    (i % W = W - 1 ∧ (i + 1) % W = 0 ∧ (i + 1) / W = i / W + 1) ∨
    (i % W < W - 1 ∧ (i + 1) % W = i % W + 1 ∧ (i + 1) / W = i / W) := by
  have hw := L.width
  have h1 := Nat.mod_lt i (show W > 0 by omega)
  have h2 := Nat.div_add_mod i W
  by_cases h : i % W = W - 1
  · left
    have := divmod L (i / W + 1) 0 (by omega)
    rw [show W * (i / W + 1) + 0 = i + 1 by rw [Nat.mul_add]; omega] at this
    exact ⟨h, this.2, this.1⟩
  · right
    have := divmod L (i / W) (i % W + 1) (by omega)
    rw [show W * (i / W) + (i % W + 1) = i + 1 by omega] at this
    exact ⟨by omega, this.2, this.1⟩

/-- Writing a word `z` that ends with bit `i` after `i / W` packed words. -/
theorem append_last {L : Limits W} {q : Buf W} (hq : q.Shape L) (g : Good q.items) {i : Nat}
    (l : q.items.length = i / W) {z : BitVec W} (hz : ∀ j, i % W < j → z.getLsbD j = false) :
    (Bitmap.mk (i + 1) (if z = BitVec.allOnes W then insertEmptyWord L q true
      else insertLiteralWord L q z)).Canonical L ∨ z = 0#W := by
  have hw := L.width
  by_cases h0 : z = 0#W
  · exact .inr h0
  left
  rcases succ_mod L i with ⟨h1, h2, h3⟩ | ⟨h1, h2, h3⟩
  · have : (if z = BitVec.allOnes W then insertEmptyWord L q true else insertLiteralWord L q z) =
        addItem L q (z, !clean z) := by
      split
      · rename_i e; subst e; simp [addItem, clean, h0]
      · rename_i e; simp [addItem, clean, h0, e]
    rw [this]
    have hi := items_addItem L q (valid_good z)
    exact canonical_full h2 (shape_addItem hq _) (by rw [hi]; exact good_append g (good_word _))
      (by rw [hi, h3]; simp [l])
  · have : z ≠ BitVec.allOnes W := by
      rintro rfl; have := hz (W - 1) (by omega); simp at this; omega
    rw [ite_eq_right this]
    exact canonical_partial (by omega) hq g (by omega) (mask_of_bits L fun j hj => hz j (by omega))

/-- **`set(i)` past the end keeps the canonical form**, sets bit `i`, and no other. -/
theorem extendAndSet_canonical {L : Limits W} {b : Bitmap W} (h : b.Canonical L) {i : Nat}
    (hi : b.size ≤ i) :
    (extendAndSet L b i).Canonical L ∧
    ∀ j ≤ i, (extendAndSet L b i).get j = (b.get j || decide (j = i)) := by
  have hW := L.width
  have ht := totalWords_succ L i
  have hbit := getLsbD_bitWord L i
  have eqi : ∀ j, j / W = i / W → (j % W = i % W ↔ j = i) := by
    intro j hq
    have h1 := Nat.div_add_mod j W
    have h2 := Nat.div_add_mod i W
    rw [hq] at h1
    constructor <;> intro h
    · omega
    · rw [h]
  have divle : ∀ j ≤ i, j / W ≤ i / W := fun j hj => Nat.div_le_div_right hj
  have hle := divle _ hi
  by_cases hd : totalWords W (i + 1) - totalWords W b.size > 0
  · -- the last word of `b` is now complete; pack it
    obtain ⟨c, hcdef, hcs, hcg, hcl, hcb⟩ : ∃ c, (if b.buf.cur.lits.getLast? = some 0#W then
        packLastLiteralWord L b.buf else b.buf) = c ∧ c.Shape L ∧ Good c.items ∧
        c.items.length = totalWords W b.size ∧ ∀ j, bitAt c.items j = b.get j := by
      refine ⟨_, rfl, ?_⟩
      by_cases hs : b.size % W = 0
      · obtain ⟨g, l⟩ := canonical_items h hs
        have : b.buf.cur.lits.getLast? ≠ some 0#W := by
          intro e
          have := g (0#W, true) (by
            simp only [Buf.items, Marker.items, List.mem_append, List.mem_map]
            exact .inr (.inr ⟨_, List.mem_of_getLast? e, rfl⟩))
          simp [clean] at this
        rw [ite_eq_right this]
        exact ⟨h.1, g, by rw [l, totalWords_full L hs], fun _ => rfl⟩
      · obtain ⟨p, w, hp, g, l, m, e⟩ := canonical_last h hs
        have hn := Nat.mod_lt b.size (show W > 0 by omega)
        have hx : (if b.buf.cur.lits.getLast? = some 0#W then packLastLiteralWord L b.buf
            else b.buf) = addItem L p (w, !clean w) := by
          rw [e, getLast_insertLiteral, packLast_insertLiteral]
          split
          · rfl
          · rename_i h0
            have h0 : w ≠ 0#W := by simpa using h0
            have h1 : w ≠ BitVec.allOnes W := by
              rintro rfl; have := masked_bit L m (show b.size % W ≤ W - 1 by omega); simp at this; omega
            simp [addItem, clean, h0, h1]
        have hit := items_addItem L p (valid_good w)
        rw [hx, hit]
        refine ⟨shape_addItem hp _, good_append g (good_word w),
          by simp [l, totalWords_partial L hs], fun j => ?_⟩
        simp only [Bitmap.get, e, items_insertLiteralWord, bitAt, List.map_append, List.map_cons,
          List.map_nil]
    generalize hn : totalWords W (i + 1) - totalWords W b.size - 1 = n
    have hqi : (addStreamOfEmptyWords L c false n).items = c.items ++ List.replicate n (fill false, false) := by
      rw [addStreamOfEmptyWords_eq, items_addItems L _ (valid_run false n)]
    have hqs : (addStreamOfEmptyWords L c false n).Shape L := by
      rw [addStreamOfEmptyWords_eq]; exact shape_addItems hcs _
    have hqg : Good (addStreamOfEmptyWords L c false n).items := by
      rw [hqi]; exact good_append hcg (good_run false n)
    have hql : (addStreamOfEmptyWords L c false n).items.length = i / W := by rw [hqi]; simp; omega
    have hx : extendAndSet L b i =
        ⟨i + 1, insertLiteralWord L (addStreamOfEmptyWords L c false n) (bitWord W i)⟩ := by
      simp only [extendAndSet, hd, ite_true, hcdef, hn]
    have hcl' := clean_bitWord L i
    simp only [clean, Bool.or_eq_false_iff, decide_eq_false_iff_not] at hcl'
    rw [hx]
    constructor
    · have := (append_last hqs hqg hql (z := bitWord W i)
        (fun j hj => by simp [hbit]; omega)).resolve_right hcl'.1
      rwa [ite_eq_right hcl'.2] at this
    · intro j hj
      have hjle := divle j hj
      simp only [Bitmap.get, items_insertLiteralWord]
      by_cases hq : j / W = i / W
      · rw [bitAt_right (by omega), hbit]
        have : b.get j = false := by rw [← hcb]; exact bitAt_out (by omega)
        simp only [Bitmap.get] at this
        rw [this]; simp [eqi j hq]
      · have hne : j ≠ i := by rintro rfl; exact hq rfl
        rw [bitAt_left (by omega), hqi]
        simp only [hne, decide_false, Bool.or_false]
        rw [show bitAt b.buf.items j = bitAt c.items j from (hcb j).symm]
        by_cases h2 : j / W < c.items.length
        · rw [bitAt_left h2]
        · rw [bitAt_out (T := c.items) (by omega)]
          simp only [bitAt, List.getD, List.map_append]
          rw [List.getElem?_append_right (by simp; omega)]
          simp only [List.map_replicate, List.getElem?_replicate]
          split <;> simp [fill]
  · -- the bit goes in the last partial word
    have hs : b.size % W ≠ 0 := by
      intro hs; have := totalWords_full L hs; omega
    have htn := totalWords_partial L hs
    have hdiv : b.size / W = i / W := by omega
    obtain ⟨p, w, hp, g, l, m, e⟩ := canonical_last h hs
    have hnm : b.size % W ≤ i % W := by
      have h1 := Nat.div_add_mod b.size W
      have h2 := Nat.div_add_mod i W
      rw [hdiv] at h1; omega
    have hz0 : w ||| bitWord W i ≠ 0#W := by
      intro h0
      have := congrArg (fun x => x.getLsbD (i % W)) h0
      simp [hbit] at this
    have hx : extendAndSet L b i = ⟨i + 1, if w ||| bitWord W i = BitVec.allOnes W then
        insertEmptyWord L p true else insertLiteralWord L p (w ||| bitWord W i)⟩ := by
      simp only [extendAndSet, hd, ite_false, e, lits_insertLiteral_ne, mapLast_insertLiteral,
        getLast_insertLiteral, packLast_insertLiteral, Option.some.injEq]
      congr 1
      split
      · rename_i e1; rw [e1]; simp [addItem, clean, allOnes_ne_zero L]
      · rfl
    rw [hx]
    refine ⟨(append_last hp g (by omega) (fun j hj => by
      simp [hbit, masked_bit L m (show b.size % W ≤ j by omega)]; omega)).resolve_right hz0, ?_⟩
    intro j hj
    have hjle := divle j hj
    have hit : ∃ tag, (if w ||| bitWord W i = BitVec.allOnes W then insertEmptyWord L p true
        else insertLiteralWord L p (w ||| bitWord W i)).items = p.items ++ [(w ||| bitWord W i, tag)] := by
      split
      · rename_i e1; exact ⟨false, by rw [items_insertEmptyWord, e1]; rfl⟩
      · exact ⟨true, items_insertLiteralWord L p _⟩
    obtain ⟨tag, hit⟩ := hit
    simp only [Bitmap.get, hit, e, items_insertLiteralWord]
    by_cases hq : j / W = i / W
    · rw [bitAt_right (by omega), bitAt_right (by omega)]
      simp [hbit, eqi j hq]
    · have hne : j ≠ i := by rintro rfl; exact hq rfl
      rw [bitAt_left (by omega), bitAt_left (by omega)]; simp [hne]

end Ewah
