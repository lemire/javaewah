import EwahProof.Model

/-! The canonical form, its uniqueness, and the methods that append words. -/

namespace Ewah
variable {W : Nat}

/-! ### Decoding

We decode a buffer to its uncompressed words, each with a flag that tells whether it is
stored as a literal. -/

abbrev Item (W : Nat) := BitVec W × Bool

def Marker.items (m : Marker W) : List (Item W) :=
  List.replicate m.run (fill m.bit, false) ++ m.lits.map (·, true)

/-- Items of a list of markers, in buffer order. -/
def itemsOf (ms : List (Marker W)) : List (Item W) := ms.flatMap Marker.items

/-- Items of a list of markers, given most recent first. -/
def itemsRev : List (Marker W) → List (Item W)
  | [] => []
  | m :: ms => itemsRev ms ++ m.items

def Buf.items (b : Buf W) : List (Item W) := itemsRev b.prev ++ b.cur.items

/-- Bit `i` of a list of items. -/
def bitAt (l : List (Item W)) (i : Nat) : Bool := ((l.map Prod.fst).getD (i / W) 0#W).getLsbD (i % W)

/-- `get(i)` -/
def Bitmap.get (b : Bitmap W) (i : Nat) : Bool := bitAt b.buf.items i

/-! ### The canonical form -/

/-- Counts fit, and the running bit is zero when it is unused. -/
def Marker.Ok (L : Limits W) (m : Marker W) : Prop :=
  m.run ≤ L.maxRun ∧ m.lits.length ≤ L.maxLit ∧ (m.run = 0 → m.bit = false)

/-- `m'` may directly follow `m`: a new marker is only started when it has to be. -/
def Link (L : Limits W) (m m' : Marker W) : Prop :=
  (m'.run = 0 → m'.lits ≠ [] ∧ m.lits.length = L.maxLit) ∧
  (0 < m'.run → m.lits = [] → 0 < m.run ∧ (m.bit = m'.bit → m.run = L.maxRun))

def ShapeFrom (L : Limits W) : List (Marker W) → Marker W → Prop
  | [], c => c.Ok L
  | m :: ms, c => c.Ok L ∧ Link L m c ∧ ShapeFrom L ms m

/-- The markers are as few as possible. -/
def Buf.Shape (L : Limits W) (b : Buf W) : Prop := ShapeFrom L b.prev b.cur

/-- Complete words are literals exactly when they are neither 0 nor ~0. -/
def Good (l : List (Item W)) : Prop := ∀ x ∈ l, x.2 = !clean x.1

/-- The canonical form: as few markers as possible, `size / W` complete words, packed, and then
the last partial word, if any, as a literal with its unused bits zero. -/
def Bitmap.Canonical (L : Limits W) (b : Bitmap W) : Prop :=
  b.buf.Shape L ∧ ∃ T t, b.buf.items = T ++ t ∧ Good T ∧ T.length = b.size / W ∧
    if b.size % W = 0 then t = [] else ∃ w, t = [(w, true)] ∧ w &&& tailMask W b.size = w

/-! ### Basic facts -/

theorem ShapeFrom.ok {L : Limits W} {ps : List (Marker W)} {c : Marker W} (h : ShapeFrom L ps c) :
    c.Ok L := by
  cases ps with
  | nil => exact h
  | cons => exact h.1

theorem shape_empty (L : Limits W) : (emptyBuf : Buf W).Shape L :=
  ⟨Nat.zero_le _, Nat.zero_le _, fun _ => rfl⟩

@[simp] theorem items_empty : (emptyBuf : Buf W).items = [] := rfl

theorem allOnes_ne_zero (L : Limits W) : BitVec.allOnes W ≠ 0#W := by
  intro h
  have h2 := congrArg (fun x => x.getLsbD 0) h
  have := L.width
  simp at h2; omega

@[simp] theorem clean_fill (v : Bool) : clean (fill v : BitVec W) = true := by
  cases v <;> simp [clean, fill]

theorem fill_ne (L : Limits W) (v : Bool) : decide ((fill v : BitVec W) ≠ 0#W) = v := by
  cases v <;> simp [fill, allOnes_ne_zero L]

theorem clean_eq_fill {w : BitVec W} (h : clean w = true) : w = fill (decide (w ≠ 0#W)) := by
  simp [clean] at h
  by_cases h0 : w = 0#W
  · simp [h0, fill]
  · simp [fill, h.resolve_left h0]

theorem insertEmptyWord_eq (L : Limits W) (ps : List (Marker W)) (bit : Bool) (run : Nat)
    (lits : List (BitVec W)) (v : Bool) :
    insertEmptyWord L ⟨ps, ⟨bit, run, lits⟩⟩ v =
      if lits = [] ∧ (run = 0 ∨ bit = v) ∧ run < L.maxRun then ⟨ps, ⟨v, run + 1, []⟩⟩
      else ⟨⟨bit, run, lits⟩ :: ps, ⟨v, 1, []⟩⟩ := by
  have := L.runPos
  by_cases h1 : lits = [] <;> by_cases h2 : run = 0 <;> by_cases h3 : bit = v <;>
    simp [insertEmptyWord, Buf.push, h1, h2, h3]

theorem insertLiteralWord_eq (L : Limits W) (ps : List (Marker W)) (bit : Bool) (run : Nat)
    (lits : List (BitVec W)) (w : BitVec W) :
    insertLiteralWord L ⟨ps, ⟨bit, run, lits⟩⟩ w =
      if lits.length ≥ L.maxLit then ⟨⟨bit, run, lits⟩ :: ps, ⟨false, 0, [w]⟩⟩
      else ⟨ps, ⟨bit, run, lits ++ [w]⟩⟩ := by
  simp [insertLiteralWord, Buf.push]

/-! ### Appending one item -/

/-- Append a word as a literal, or as part of a run. -/
def addItem (L : Limits W) (b : Buf W) (x : Item W) : Buf W :=
  if x.2 then insertLiteralWord L b x.1 else insertEmptyWord L b (x.1 ≠ 0#W)

/-- Words in runs are 0 or ~0. -/
def Valid (x : Item W) : Prop := x.2 = false → clean x.1 = true

theorem addItem_lit (L : Limits W) (b : Buf W) (w : BitVec W) :
    addItem L b (w, true) = insertLiteralWord L b w := by simp [addItem]

theorem addItem_fill (L : Limits W) (b : Buf W) (v : Bool) :
    addItem L b (fill v, false) = insertEmptyWord L b v := by
  have := fill_ne L v
  simp only [addItem, this]; simp

theorem addWord_eq (L : Limits W) (b : Buf W) (w : BitVec W) :
    addWord L b w = addItem L b (w, !clean w) := by
  by_cases h0 : w = 0#W
  · simp [addWord, addItem, clean, h0]
  · by_cases h1 : w = BitVec.allOnes W
    · subst h1; simp [addWord, addItem, clean, h0]
    · simp [addWord, addItem, clean, h0, h1]

theorem valid_good (w : BitVec W) : Valid (w, !clean w) := by intro h; simpa using h

theorem items_insertEmptyWord (L : Limits W) (b : Buf W) (v : Bool) :
    (insertEmptyWord L b v).items = b.items ++ [(fill v, false)] := by
  obtain ⟨ps, ⟨bit, run, lits⟩⟩ := b
  rw [insertEmptyWord_eq]
  split
  · rename_i h
    obtain ⟨rfl, h2, -⟩ := h
    rcases h2 with rfl | rfl <;> simp [Buf.items, Marker.items, List.replicate_succ']
  · simp [Buf.items, Marker.items, itemsRev]

theorem items_insertLiteralWord (L : Limits W) (b : Buf W) (w : BitVec W) :
    (insertLiteralWord L b w).items = b.items ++ [(w, true)] := by
  obtain ⟨ps, ⟨bit, run, lits⟩⟩ := b
  rw [insertLiteralWord_eq]
  split <;> simp [Buf.items, Marker.items, itemsRev]

theorem items_addItem (L : Limits W) (b : Buf W) {x : Item W} (h : Valid x) :
    (addItem L b x).items = b.items ++ [x] := by
  obtain ⟨w, _ | _⟩ := x
  · obtain ⟨v, rfl⟩ : ∃ v, w = fill v := ⟨_, clean_eq_fill (h rfl)⟩
    rw [addItem_fill, items_insertEmptyWord]
  · rw [addItem_lit, items_insertLiteralWord]

theorem shape_insertEmptyWord {L : Limits W} {b : Buf W} (h : b.Shape L) (v : Bool) :
    (insertEmptyWord L b v).Shape L := by
  obtain ⟨ps, ⟨bit, run, lits⟩⟩ := b
  have ho : run ≤ L.maxRun := (ShapeFrom.ok h).1
  have := L.runPos
  rw [insertEmptyWord_eq]
  split
  · rename_i hc
    obtain ⟨rfl, h2, h3⟩ := hc
    have ok : Marker.Ok L ⟨v, run + 1, []⟩ := ⟨h3, by simp, by simp⟩
    cases ps with
    | nil => exact ok
    | cons m ms =>
      obtain ⟨_, hl, hp⟩ := h
      have hr : run ≠ 0 := fun h0 => (hl.1 h0).1 rfl
      refine ⟨ok, ⟨by simp, fun _ hm => ?_⟩, hp⟩
      have := hl.2 (Nat.pos_of_ne_zero hr) hm
      have hb : bit = v := h2.resolve_left hr
      subst hb; exact this
  · rename_i hc
    refine ⟨⟨this, by simp, by simp⟩, ⟨by simp, fun _ hm => ?_⟩, h⟩
    simp only at hm ⊢
    subst hm
    have h0 : run ≠ 0 := fun h0 => hc ⟨rfl, .inl h0, by omega⟩
    refine ⟨by omega, fun hb => ?_⟩
    have : ¬ run < L.maxRun := fun h => hc ⟨rfl, .inr hb, h⟩
    omega

theorem shape_insertLiteralWord {L : Limits W} {b : Buf W} (h : b.Shape L) (w : BitVec W) :
    (insertLiteralWord L b w).Shape L := by
  obtain ⟨ps, ⟨bit, run, lits⟩⟩ := b
  obtain ⟨o1, o2, o3⟩ := ShapeFrom.ok h
  have := L.litPos
  simp only at o1 o2 o3
  rw [insertLiteralWord_eq]
  split
  · rename_i hc
    exact ⟨⟨Nat.zero_le _, this, fun _ => rfl⟩,
      ⟨fun _ => ⟨by simp, Nat.le_antisymm o2 hc⟩, by simp⟩, h⟩
  · rename_i hc
    have ok : Marker.Ok L ⟨bit, run, lits ++ [w]⟩ := ⟨o1, by simp; omega, o3⟩
    cases ps with
    | nil => exact ok
    | cons m ms =>
      obtain ⟨_, hl, hp⟩ := h
      exact ⟨ok, ⟨fun hr => ⟨by simp, (hl.1 hr).2⟩, hl.2⟩, hp⟩

theorem shape_addItem {L : Limits W} {b : Buf W} (h : b.Shape L) (x : Item W) :
    (addItem L b x).Shape L := by
  simp only [addItem]; split
  · exact shape_insertLiteralWord h _
  · exact shape_insertEmptyWord h _

/-- Every nonempty buffer with as few markers as possible comes from appending one item. -/
theorem shape_step {L : Limits W} {b : Buf W} (h : b.Shape L) (hne : b.items ≠ []) :
    ∃ p x, p.Shape L ∧ Valid x ∧ b = addItem L p x := by
  obtain ⟨ps, ⟨bit, run, lits⟩⟩ := b
  have hlp := L.litPos
  have hrp := L.runPos
  obtain ⟨o1, o2, o3⟩ := ShapeFrom.ok h
  simp only at o1 o2 o3
  have vf : ∀ v : Bool, Valid ((fill v, false) : Item W) := fun v _ => clean_fill v
  have vl : ∀ w : BitVec W, Valid (w, true) := fun _ h => by simp at h
  rcases List.eq_nil_or_concat lits with hl | ⟨l, w, hl⟩
  · subst hl
    cases run with
    | zero =>
      cases ps with
      | nil => simp [Buf.items, itemsRev, Marker.items] at hne
      | cons m ms => exact absurd rfl (h.2.1.1 rfl).1
    | succ r =>
      by_cases hr : r = 0
      · subst hr
        cases ps with
        | nil =>
          refine ⟨emptyBuf, _, shape_empty L, vf bit, ?_⟩
          rw [addItem_fill, emptyBuf, insertEmptyWord_eq]; simp [hrp]
        | cons m ms =>
          obtain ⟨_, hk, hp⟩ := h
          refine ⟨⟨ms, m⟩, _, hp, vf bit, ?_⟩
          have hk := hk.2 (by simp)
          obtain ⟨mb, mr, ml⟩ := m
          simp only at hk
          rw [addItem_fill, insertEmptyWord_eq, ite_eq_right]
          rintro ⟨a, b, c⟩
          obtain ⟨k1, k2⟩ := hk a
          have := k2 (b.resolve_left (by omega))
          omega
      · refine ⟨⟨ps, ⟨bit, r, []⟩⟩, _, ?_, vf bit, ?_⟩
        · cases ps with
          | nil => exact ⟨by simp only; omega, by simp, by simp [hr]⟩
          | cons m ms =>
            obtain ⟨_, hk, hp⟩ := h
            exact ⟨⟨by simp only; omega, by simp, by simp [hr]⟩,
              ⟨by simp [hr], fun _ => hk.2 (by simp)⟩, hp⟩
        · rw [addItem_fill, insertEmptyWord_eq, ite_eq_left ⟨rfl, .inr rfl, by omega⟩]
  · rw [List.concat_eq_append] at hl
    subst hl
    simp at o2
    have ok : Marker.Ok L ⟨bit, run, l⟩ := ⟨o1, by simp only; omega, o3⟩
    have eq : (⟨ps, ⟨bit, run, l ++ [w]⟩⟩ : Buf W) = addItem L ⟨ps, ⟨bit, run, l⟩⟩ (w, true) := by
      rw [addItem_lit, insertLiteralWord_eq, ite_eq_right (by omega)]
    cases ps with
    | nil => exact ⟨⟨[], ⟨bit, run, l⟩⟩, _, ok, vl w, eq⟩
    | cons m ms =>
      obtain ⟨_, hk, hp⟩ := h
      by_cases hc : run = 0 ∧ l = []
      · obtain ⟨rfl, rfl⟩ := hc
        refine ⟨⟨ms, m⟩, _, hp, vl w, ?_⟩
        have hf := (hk.1 rfl).2
        have hb := o3 rfl
        subst hb
        obtain ⟨mb, mr, ml⟩ := m
        simp only at hf
        rw [addItem_lit, insertLiteralWord_eq, ite_eq_left (by omega)]; rfl
      · exact ⟨⟨m :: ms, ⟨bit, run, l⟩⟩, _,
          ⟨ok, ⟨fun hr => ⟨fun hl => hc ⟨hr, hl⟩, (hk.1 hr).2⟩, hk.2⟩, hp⟩, vl w, eq⟩

/-- The last item of a buffer can be taken back. -/
theorem shape_snoc {L : Limits W} {b : Buf W} (h : b.Shape L) {T : List (Item W)} {x : Item W}
    (e : b.items = T ++ [x]) : ∃ p, p.Shape L ∧ p.items = T ∧ Valid x ∧ b = addItem L p x := by
  obtain ⟨p, y, hp, hy, rfl⟩ := shape_step h (by rw [e]; simp)
  rw [items_addItem L p hy] at e
  obtain ⟨e1, e2⟩ := List.append_inj' e rfl
  simp at e2; subst e2
  exact ⟨p, hp, e1, hy, rfl⟩

/-- A buffer with as few markers as possible is a function of its items. -/
theorem shape_unique {L : Limits W} {a b : Buf W} (ha : a.Shape L) (hb : b.Shape L)
    (h : a.items = b.items) : a = b := by
  generalize hn : a.items.length = n
  induction n generalizing a b with
  | zero =>
    have ea : a.items = [] := List.length_eq_zero_iff.1 hn
    have key : ∀ c : Buf W, c.Shape L → c.items = [] → c = emptyBuf := by
      rintro ⟨ps, ⟨bit, run, lits⟩⟩ hc he
      simp [Buf.items, Marker.items] at he
      obtain ⟨_, h1, h2⟩ := he
      subst h1 h2
      cases ps with
      | nil => have := (ShapeFrom.ok hc).2.2 rfl; simp at this; simp [emptyBuf, this]
      | cons m ms => exact absurd rfl (hc.2.1.1 rfl).1
    rw [key a ha ea, key b hb (h ▸ ea)]
  | succ n ih =>
    have na : a.items ≠ [] := by intro e; simp [e] at hn
    obtain ⟨p, w, hp, hw, rfl⟩ := shape_step ha na
    obtain ⟨q, x, hq, hx, rfl⟩ := shape_step hb (h ▸ na)
    rw [items_addItem L p hw] at h hn
    rw [items_addItem L q hx] at h
    obtain ⟨h1, h2⟩ := List.append_inj' h rfl
    simp at h2 hn
    rw [ih hp hq h1 hn, h2]

/-! ### Appending many items -/

/-- Append items one at a time. -/
def addItems (L : Limits W) (b : Buf W) (l : List (Item W)) : Buf W := l.foldl (addItem L) b

theorem addItems_append (L : Limits W) (b : Buf W) (l l' : List (Item W)) :
    addItems L b (l ++ l') = addItems L (addItems L b l) l' := List.foldl_append

theorem shape_addItems {L : Limits W} {b : Buf W} (h : b.Shape L) (l : List (Item W)) :
    (addItems L b l).Shape L := by
  induction l generalizing b with
  | nil => exact h
  | cons x l ih => exact ih (shape_addItem h x)

theorem items_addItems (L : Limits W) (b : Buf W) {l : List (Item W)} (h : ∀ x ∈ l, Valid x) :
    (addItems L b l).items = b.items ++ l := by
  induction l generalizing b with
  | nil => simp [addItems]
  | cons x l ih =>
    have := ih (addItem L b x) (fun y hy => h y (by simp [hy]))
    simp only [addItems, List.foldl_cons] at this ⊢
    rw [this, items_addItem L b (h x (by simp))]; simp

theorem valid_run (v : Bool) (n : Nat) : ∀ x ∈ List.replicate n ((fill v, false) : Item W), Valid x := by
  intro x hx; rw [List.eq_of_mem_replicate hx]; exact fun _ => clean_fill v

theorem valid_lits (ws : List (BitVec W)) : ∀ x ∈ ws.map ((·, true) : BitVec W → Item W), Valid x := by
  intro x hx h
  simp at hx; obtain ⟨_, _, rfl⟩ := hx; simp at h

theorem addRun_grow (L : Limits W) (ps : List (Marker W)) (v : Bool) (r n : Nat)
    (h : n ≤ L.maxRun - r) :
    addItems L ⟨ps, ⟨v, r, []⟩⟩ (List.replicate n (fill v, false)) = ⟨ps, ⟨v, r + n, []⟩⟩ := by
  induction n generalizing r with
  | zero => rfl
  | succ n ih =>
    rw [List.replicate_succ, addItems, List.foldl_cons, addItem_fill, insertEmptyWord_eq,
      ite_eq_left ⟨rfl, .inr rfl, by omega⟩]
    have := ih (r + 1) (by omega)
    rw [addItems] at this; rw [this]; simp; omega

/-- On a marker that cannot take a clean word `v`, a fresh marker takes up to `maxRun`. -/
theorem addRun_fresh (L : Limits W) (b : Buf W) (v : Bool) (n : Nat)
    (hb : insertEmptyWord L b v = b.push ⟨v, 1, []⟩) (h0 : 0 < n) (h : n ≤ L.maxRun) :
    addItems L b (List.replicate n (fill v, false)) = b.push ⟨v, n, []⟩ := by
  obtain ⟨k, rfl⟩ : ∃ k, n = k + 1 := ⟨n - 1, by omega⟩
  rw [List.replicate_succ, addItems, List.foldl_cons, addItem_fill, hb, Buf.push]
  have := addRun_grow L (b.cur :: b.prev) v 1 k (by omega)
  rw [addItems] at this; rw [this]; simp [Buf.push]; omega

theorem pushRuns_eq (L : Limits W) (b : Buf W) (v : Bool) (n : Nat)
    (hb : n ≠ 0 → insertEmptyWord L b v = b.push ⟨v, 1, []⟩) :
    pushRuns L b v n = addItems L b (List.replicate n (fill v, false)) := by
  have hp := L.runPos
  induction n using Nat.strongRecOn generalizing b with
  | ind n ih =>
    rw [pushRuns]
    split
    · rename_i h
      rw [ih (n - L.maxRun) (by omega)]
      · conv => rhs; rw [show n = L.maxRun + (n - L.maxRun) by omega, ← List.replicate_append_replicate,
          addItems_append]
        rw [addRun_fresh L b v _ (hb (by omega)) hp (Nat.le_refl _)]
      · intro _
        rw [Buf.push, insertEmptyWord_eq, ite_eq_right (by omega)]; rfl
    · split
      · rw [addRun_fresh L b v n (hb (by omega)) (by omega) (by omega)]
      · have : n = 0 := by omega
        subst this; rfl

/-- `addStreamOfEmptyWords` is repeated `insertEmptyWord`. -/
theorem addStreamOfEmptyWords_eq (L : Limits W) (b : Buf W) (v : Bool) (n : Nat) :
    addStreamOfEmptyWords L b v n = addItems L b (List.replicate n (fill v, false)) := by
  have hp := L.runPos
  rw [addStreamOfEmptyWords]
  split
  · rename_i h; subst h; rfl
  · rename_i hn
    have grow : ∀ (ps : List (Marker W)) (r : Nat),
        pushRuns L ⟨ps, ⟨v, r + (if n < L.maxRun - r then n else L.maxRun - r), []⟩⟩ v
          (n - (if n < L.maxRun - r then n else L.maxRun - r)) =
        addItems L ⟨ps, ⟨v, r, []⟩⟩ (List.replicate n (fill v, false)) := by
      intro ps r
      generalize hk : (if n < L.maxRun - r then n else L.maxRun - r) = k
      have hk1 : k ≤ n ∧ k ≤ L.maxRun - r ∧ (k = n ∨ L.maxRun ≤ r + k) := by split at hk <;> omega
      rw [pushRuns_eq, ← addRun_grow L ps v r k hk1.2.1, ← addItems_append,
        List.replicate_append_replicate]
      · congr 2; omega
      · intro h
        rw [insertEmptyWord_eq, ite_eq_right (by omega)]; rfl
    obtain ⟨ps, ⟨bit, run, lits⟩⟩ := b
    have first : ∀ b₀ b₁ : Buf W, insertEmptyWord L b₀ v = insertEmptyWord L b₁ v →
        addItems L b₀ (List.replicate n (fill v, false)) =
          addItems L b₁ (List.replicate n (fill v, false)) := by
      intro b₀ b₁ h
      obtain ⟨k, rfl⟩ : ∃ k, n = k + 1 := ⟨n - 1, by omega⟩
      simp only [List.replicate_succ, addItems, List.foldl_cons, addItem_fill, h]
    by_cases c1 : bit ≠ v ∧ run = 0 ∧ lits = []
    · simp only [ite_eq_left c1]
      obtain ⟨_, rfl, rfl⟩ := c1
      rw [grow]
      exact first _ _ (by simp [insertEmptyWord_eq, hp])
    · simp only [ite_eq_right c1]
      by_cases c2 : lits ≠ [] ∨ bit ≠ v
      · simp only [ite_eq_left c2, Buf.push]
        rw [grow]
        apply first
        rw [insertEmptyWord_eq, insertEmptyWord_eq, ite_eq_left ⟨rfl, .inl rfl, hp⟩, ite_eq_right]
        rintro ⟨a, b, _⟩
        have hb := c2.resolve_left (by simp [a])
        exact c1 ⟨hb, b.resolve_right hb, a⟩
      · simp only [ite_eq_right c2]
        have hl : lits = [] := Classical.byContradiction fun h => c2 (.inl h)
        have hb : bit = v := Classical.byContradiction fun h => c2 (.inr h)
        subst hl hb
        exact grow ps run

theorem addLits_grow (L : Limits W) (ps : List (Marker W)) (bit : Bool) (run : Nat)
    (lits ws : List (BitVec W)) (h : ws.length ≤ L.maxLit - lits.length) :
    addItems L ⟨ps, ⟨bit, run, lits⟩⟩ (ws.map (·, true)) = ⟨ps, ⟨bit, run, lits ++ ws⟩⟩ := by
  induction ws generalizing lits with
  | nil => simp [addItems]
  | cons w ws ih =>
    simp only [List.length_cons] at h
    rw [List.map_cons, addItems, List.foldl_cons, addItem_lit, insertLiteralWord_eq,
      ite_eq_right (by omega)]
    have := ih (lits ++ [w]) (by simp; omega)
    rw [addItems] at this; rw [this]; simp

/-- `addStreamOfLiteralWords` is repeated `insertLiteralWord`. -/
theorem addStreamOfLiteralWords_eq (L : Limits W) (b : Buf W) (ws : List (BitVec W)) :
    addStreamOfLiteralWords L b ws = addItems L b (ws.map (·, true)) := by
  have hp := L.litPos
  fun_induction addStreamOfLiteralWords L b ws with
  | case1 => rfl
  | case2 b ws h canAdd c h2 =>
    obtain ⟨ps, ⟨bit, run, lits⟩⟩ := b
    have hl : ws.length ≤ canAdd := by simpa using h2
    have hc : canAdd = min ws.length (L.maxLit - lits.length) := rfl
    rw [addLits_grow L ps bit run lits ws (by omega)]
    simp [c, List.take_of_length_le hl]
  | case3 b ws h canAdd c h2 ih =>
    obtain ⟨ps, ⟨bit, run, lits⟩⟩ := b
    have hl : ¬ ws.length ≤ canAdd := by simpa using h2
    have hc : canAdd = min ws.length (L.maxLit - lits.length) := rfl
    rw [ih]
    conv => rhs; rw [← List.take_append_drop canAdd ws, List.map_append, addItems_append,
      addLits_grow L ps bit run lits _ (by simp; omega)]
    obtain ⟨w, r, hw⟩ := List.exists_cons_of_ne_nil h2
    rw [hw]
    simp only [List.map_cons, addItems, List.foldl_cons, addItem_lit, c, Buf.push]
    rw [insertLiteralWord_eq, insertLiteralWord_eq, ite_eq_right (by simp; omega),
      ite_eq_left (by simp; omega)]
    rfl

theorem addWords_eq (L : Limits W) (b : Buf W) (ws : List (BitVec W)) :
    ws.foldl (addWord L) b = addItems L b (ws.map fun w => (w, !clean w)) := by
  induction ws generalizing b with
  | nil => rfl
  | cons w ws ih => simp only [List.foldl_cons, List.map_cons, addItems]; rw [ih, addWord_eq]; rfl

/-- A copied block of literal words is packed when only its last word may be 0 or ~0, as is
the case in canonical bitmaps (`canonical_block`). -/
theorem writeLiteralWords_eq (L : Limits W) (b : Buf W) (ws : List (BitVec W))
    (h : ∀ w ∈ ws.dropLast, clean w = false) :
    writeLiteralWords L b ws = addItems L b (ws.map fun w => (w, !clean w)) := by
  -- the middle of the block has no clean word
  have hm : ∀ w ∈ ((ws.dropWhile clean).reverse.dropWhile clean).reverse, clean w = false := by
    intro w hw
    rw [List.mem_reverse] at hw
    rcases List.eq_nil_or_concat ws with rfl | ⟨l, z, rfl⟩
    · simp at hw
    · rw [List.concat_eq_append] at hw h
      simp only [List.dropLast_concat] at h
      by_cases hz : clean z = true
      · rcases l with _ | ⟨y, l⟩
        · simp [hz] at hw
        · rw [List.cons_append, List.dropWhile_cons_of_neg (by simp [h y]), ← List.cons_append,
            List.reverse_append, List.reverse_singleton, List.singleton_append,
            List.dropWhile_cons_of_pos hz] at hw
          exact h w (List.mem_reverse.1 ((List.dropWhile_sublist _).subset hw))
      · have := (List.dropWhile_sublist _).subset (List.mem_reverse.1 ((List.dropWhile_sublist _).subset hw))
        rcases List.mem_append.1 this with h1 | h1
        · exact h w h1
        · simp at h1; subst h1; simpa using hz
  have split : ws = ws.takeWhile clean ++ (((ws.dropWhile clean).reverse.dropWhile clean).reverse ++
      ((ws.dropWhile clean).reverse.takeWhile clean).reverse) := by
    rw [← List.reverse_append, List.takeWhile_append_dropWhile, List.reverse_reverse,
      List.takeWhile_append_dropWhile]
  simp only [writeLiteralWords]
  rw [addWords_eq, addWords_eq, addStreamOfLiteralWords_eq]
  conv => rhs; rw [split]
  rw [List.map_append, List.map_append, addItems_append, addItems_append]
  congr 2
  apply List.map_congr_left
  intro w hw; simp [hm w hw]

/-! ### Bits -/

theorem bitAt_left {T t : List (Item W)} {i : Nat} (h : i / W < T.length) :
    bitAt (T ++ t) i = bitAt T i := by
  simp only [bitAt, List.map_append, List.getD]
  rw [List.getElem?_append_left (by simpa using h)]

theorem bitAt_right {T t : List (Item W)} {x : Item W} {i : Nat} (h : i / W = T.length) :
    bitAt (T ++ x :: t) i = x.1.getLsbD (i % W) := by
  simp only [bitAt, List.map_append, List.getD]
  rw [List.getElem?_append_right (by simp; omega)]
  simp [h]

theorem bitAt_out {T : List (Item W)} {i : Nat} (h : T.length ≤ i / W) : bitAt T i = false := by
  simp only [bitAt, List.getD]; rw [List.getElem?_eq_none (by simpa using h)]; simp

theorem getLsbD_tailMask (L : Limits W) (size j : Nat) :
    (tailMask W size).getLsbD j = decide (j < size % W) := by
  have := Nat.mod_lt size (show W > 0 by have := L.width; omega)
  simp [tailMask, BitVec.getLsbD_ushiftRight]; omega

theorem masked_bit (L : Limits W) {size : Nat} {w : BitVec W} (h : w &&& tailMask W size = w) {j : Nat}
    (hj : size % W ≤ j) : w.getLsbD j = false := by
  rw [← h]; simp [getLsbD_tailMask L]; omega

theorem mask_of_bits (L : Limits W) {size : Nat} {w : BitVec W}
    (h : ∀ j, size % W ≤ j → w.getLsbD j = false) : w &&& tailMask W size = w := by
  apply BitVec.eq_of_getLsbD_eq
  intro j _
  by_cases hj : j < size % W
  · simp [getLsbD_tailMask L, hj]
  · simp [getLsbD_tailMask L, h j (by omega)]

theorem mask_idem (size : Nat) (w : BitVec W) :
    w &&& tailMask W size &&& tailMask W size = w &&& tailMask W size := by
  rw [BitVec.and_assoc, BitVec.and_self]

/-- Items with the same bits are the same. -/
theorem good_ext (L : Limits W) {S T : List (Item W)} (hS : Good S) (hT : Good T)
    (hl : S.length = T.length) (h : ∀ i, i / W < S.length → bitAt S i = bitAt T i) : S = T := by
  have hW : 0 < W := by have := L.width; omega
  apply List.ext_getElem hl
  intro k h1 h2
  have : S[k].1 = T[k].1 := by
    apply BitVec.eq_of_getLsbD_eq
    intro j hj
    have hd : (k * W + j) / W = k := by
      rw [Nat.add_comm, Nat.add_mul_div_right _ _ hW, Nat.div_eq_of_lt hj, Nat.zero_add]
    have hm : (k * W + j) % W = j := by
      rw [Nat.add_comm, Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt hj]
    have := h (k * W + j) (by omega)
    simpa [bitAt, hd, hm, List.getD, h1, h2] using this
  exact Prod.ext this (by rw [hS _ (List.getElem_mem h1), hT _ (List.getElem_mem h2), this])

/-- **There is only one canonical form**: two canonical bitmaps with the same size and the
same bits have identical buffers (and identical `rlw.position`). -/
theorem canonical_unique (L : Limits W) {a b : Bitmap W} (ha : a.Canonical L) (hb : b.Canonical L)
    (hsize : a.size = b.size) (hbits : ∀ i < a.size, a.get i = b.get i) : a = b := by
  have hW : 0 < W := by have := L.width; omega
  obtain ⟨sa, x⟩ := a
  obtain ⟨sb, y⟩ := b
  simp only at hsize
  subst hsize
  obtain ⟨shx, S, s, ex, gS, lS, cs⟩ := ha
  obtain ⟨shy, T, t, ey, gT, lT, ct⟩ := hb
  simp only [Bitmap.get] at *
  rw [ex, ey] at hbits
  have hdm := Nat.div_add_mod sa W
  have hST : S = T := by
    apply good_ext L gS gT (by omega)
    intro i hi
    have hlt : i < sa := by
      have h1 := Nat.div_add_mod i W
      have h2 := Nat.mod_lt i hW
      have h3 := Nat.mul_le_mul_left W (show i / W + 1 ≤ sa / W by omega)
      rw [Nat.mul_add] at h3; omega
    have := hbits i hlt
    rwa [bitAt_left hi, bitAt_left (by omega)] at this
  subst hST
  have hst : s = t := by
    by_cases hs : sa % W = 0
    · rw [ite_eq_left hs] at cs ct; rw [cs, ct]
    · rw [ite_eq_right hs] at cs ct
      obtain ⟨w, rfl, mw⟩ := cs
      obtain ⟨z, rfl, mz⟩ := ct
      have : w = z := by
        apply BitVec.eq_of_getLsbD_eq
        intro j hj
        by_cases hjs : j < sa % W
        · have hd : (W * (sa / W) + j) / W = sa / W := by
            rw [Nat.mul_add_div hW, Nat.div_eq_of_lt hj, Nat.add_zero]
          have hm : (W * (sa / W) + j) % W = j := by
            rw [Nat.mul_add_mod, Nat.mod_eq_of_lt hj]
          have := hbits (W * (sa / W) + j) (by omega)
          rwa [bitAt_right (by omega), bitAt_right (by omega), hm] at this
        · rw [masked_bit L mw (by omega), masked_bit L mz (by omega)]
      rw [this]
  subst hst
  rw [shape_unique shx shy (ex.trans ey.symm)]

/-- In a canonical bitmap, only the last literal word of a marker may be 0 or ~0. This holds
for any block `ws` of consecutive literal words. -/
theorem canonical_block {L : Limits W} {b : Bitmap W} (h : b.Canonical L) {xs ys : List (Item W)}
    {ws : List (BitVec W)} (e : b.buf.items = xs ++ ws.map (·, true) ++ ys) :
    ∀ w ∈ ws.dropLast, clean w = false := by
  obtain ⟨-, T, t, e', hT, -, ht⟩ := h
  intro w hw
  rcases List.eq_nil_or_concat ws with rfl | ⟨l, z, rfl⟩
  · simp at hw
  · rw [List.concat_eq_append] at hw e
    simp only [List.dropLast_concat] at hw
    have tl : t.length ≤ 1 := by
      split at ht
      · simp [ht]
      · obtain ⟨_, rfl, _⟩ := ht; simp
    have hmem : ((w, true) : Item W) ∈ b.buf.items.dropLast := by
      rw [e]
      have : xs ++ List.map (·, true) (l ++ [z]) ++ ys =
          (xs ++ l.map (·, true)) ++ ((z, true) :: ys) := by simp
      rw [this, List.dropLast_append_of_ne_nil (by simp)]
      simp [hw]
    have : ((w, true) : Item W) ∈ T := by
      rw [e'] at hmem
      rcases t with _ | ⟨y, t⟩
      · rw [List.append_nil] at hmem; exact (List.dropLast_sublist _).subset hmem
      · have : t = [] := by simpa using tl
        subst this
        simpa using hmem
    simpa using (hT _ this).symm

/-- In a canonical bitmap, a block of literal words that is not at the end has no 0 or ~0. -/
theorem canonical_inner_block {L : Limits W} {b : Bitmap W} (h : b.Canonical L)
    {xs ys : List (Item W)} {ws : List (BitVec W)} (e : b.buf.items = xs ++ ws.map (·, true) ++ ys)
    (hy : ys ≠ []) : ∀ w ∈ ws, clean w = false := by
  obtain ⟨-, T, t, e', hT, -, ht⟩ := h
  have tl : t.length ≤ 1 := by
    split at ht
    · simp [ht]
    · obtain ⟨_, rfl, _⟩ := ht; simp
  intro w hw
  have hmem : ((w, true) : Item W) ∈ b.buf.items.dropLast := by
    rw [e, List.dropLast_append_of_ne_nil hy]; simp [hw]
  have : ((w, true) : Item W) ∈ T := by
    rw [e'] at hmem
    rcases t with _ | ⟨y, t⟩
    · rw [List.append_nil] at hmem; exact (List.dropLast_sublist _).subset hmem
    · have : t = [] := by simpa using tl
      subst this
      simpa using hmem
  simpa using (hT _ this).symm

end Ewah
