import EwahProof.Tail

/-! `set(i)` and `clear(i)` within the bitmap: only the markers around the word that changes
are rewritten, and the result is still canonical. -/

namespace Ewah
variable {W : Nat}

/-! ### Markers before and after -/

/-- `ms` may follow `c`. -/
def Follows (L : Limits W) : Marker W → List (Marker W) → Prop
  | _, [] => True
  | c, m :: ms => m.Ok L ∧ Link L c m ∧ Follows L m ms

theorem shape_pushAll {L : Limits W} {b : Buf W} {ms : List (Marker W)} (h : b.Shape L)
    (hf : Follows L b.cur ms) : (b.pushAll ms).Shape L := by
  induction ms generalizing b with
  | nil => exact h
  | cons m ms ih => exact ih (b := b.push m) ⟨hf.1, hf.2.1, h⟩ hf.2.2

theorem items_pushAll (b : Buf W) (ms : List (Marker W)) :
    (b.pushAll ms).items = b.items ++ itemsOf ms := by
  induction ms generalizing b with
  | nil => simp [Buf.pushAll, itemsOf]
  | cons m ms ih =>
    have := ih (b.push m)
    simp only [Buf.pushAll, List.foldl_cons] at this ⊢
    rw [this]; simp [Buf.push, Buf.items, itemsRev, itemsOf]

theorem follows_append {L : Limits W} {c : Marker W} {xs ys : List (Marker W)}
    (h : Follows L c (xs ++ ys)) : ∃ c', Follows L c' ys := by
  induction xs generalizing c with
  | nil => exact ⟨c, h⟩
  | cons x xs ih => exact ih h.2.2

/-- A buffer split at a marker. -/
theorem shape_split {L : Limits W} {ps : List (Marker W)} {c : Marker W} (h : ShapeFrom L ps c) :
    ∀ ms, Follows L c ms → ∀ m post, ps.reverse ++ c :: ms = m :: post →
      m.Ok L ∧ Follows L m post := by
  induction ps generalizing c with
  | nil => intro ms hf m post e; simp at e; obtain ⟨rfl, rfl⟩ := e; exact ⟨h, hf⟩
  | cons p ps ih =>
    intro ms hf m post e
    exact ih h.2.2 (c :: ms) ⟨h.1, h.2.1, hf⟩ m post (by simpa using e)

theorem itemsOf_reverse (ps : List (Marker W)) : itemsOf ps.reverse = itemsRev ps := by
  induction ps with
  | nil => rfl
  | cons p ps ih => simp [itemsOf, itemsRev] at ih ⊢; rw [ih]

/-! ### The goal for one marker -/

/-- `r` is a good replacement for the markers `ps, m, post`: it has as few markers as
possible, and its items are `l`. -/
def Result (L : Limits W) (r : Buf W × List (Marker W)) (l : List (Item W)) : Prop :=
  r.1.Shape L ∧ Follows L r.1.cur r.2 ∧ r.1.items ++ itemsOf r.2 = l

theorem link_full_or {L : Limits W} {m n : Marker W} (h : Link L m n) (hl : m.lits.length ≠ L.maxLit) :
    0 < n.run ∧ (m.lits = [] → 0 < m.run ∧ (m.bit = n.bit → m.run = L.maxRun)) := by
  have : n.run ≠ 0 := fun h0 => hl (h.1 h0).2
  exact ⟨Nat.pos_of_ne_zero this, h.2 (Nat.pos_of_ne_zero this)⟩

/-- Replace the marker in front of `post`. -/
theorem follows_change {L : Limits W} {m m' : Marker W} {post : List (Marker W)} (h : Follows L m post)
    (hl : ∀ n, n.Ok L → Link L m n → Link L m' n) : Follows L m' post := by
  cases post with
  | nil => trivial
  | cons n post => exact ⟨h.1, hl n h.1 h.2.1, h.2.2⟩

theorem run_split (v : Bool) {n k : Nat} (h : k < n) :
    List.replicate n ((fill v, false) : Item W) =
      List.replicate k (fill v, false) ++ (fill v, false) :: List.replicate (n - k - 1) (fill v, false) := by
  rw [← List.replicate_succ, List.replicate_append_replicate]; congr 1; omega

theorem splitRun_result {L : Limits W} {ps : List (Marker W)} {m : Marker W} {post : List (Marker W)}
    (hs : ShapeFrom L ps m) (hf : Follows L m post) {k : Nat} (hk : k < m.run) (w : BitVec W)
    {b : Buf W} (hb : splitRun L ps m k w = some b) :
    Result L (b, post) (itemsRev ps ++ List.replicate k (fill m.bit, false) ++
      (w, true) :: (List.replicate (m.run - k - 1) (fill m.bit, false) ++ m.lits.map (·, true)
        ++ itemsOf post)) := by
  have hlp := L.litPos
  obtain ⟨bit, run, lits⟩ := m
  obtain ⟨o1, o2, o3⟩ := ShapeFrom.ok hs
  simp only at o1 o2 o3 hk ⊢
  simp only [splitRun] at hb
  split at hb
  · simp at hb
  rename_i hfull
  have hr : run ≠ L.maxRun := fun h => hfull (.inl h)
  have hl : lits.length ≠ L.maxLit := fun h => hfull (.inr h)
  -- what may follow: a run, since the literals do not fill the marker
  have next : ∀ (b' : Bool) (r : Nat) (l : List (BitVec W)), l ≠ [] ∨ (0 < r ∧ l = lits ∧ b' = bit) →
      Follows L ⟨b', r, l⟩ post := by
    intro b' r l h
    refine follows_change hf fun n _ hn => ?_
    obtain ⟨h1, h2⟩ := link_full_or hn hl
    refine ⟨fun h0 => by omega, fun _ hl' => ?_⟩
    simp only at hl'
    rcases h with h | ⟨h, rfl, rfl⟩
    · exact absurd hl' h
    · exact ⟨h, fun hb => absurd ((h2 hl').2 hb) hr⟩
  cases k with
  | zero =>
    cases ps with
    | cons p ps =>
      obtain ⟨_, hlink, hp⟩ := hs
      have okp := ShapeFrom.ok hp
      simp only at hb
      by_cases ha : run - 0 - 1 = 0
      · simp only [ha, ite_true] at hb
        split at hb
        · simp at hb
        rename_i hfit
        have h1 : run = 1 := by omega
        subst h1
        simp only [Option.some.injEq] at hb; subst hb
        refine ⟨?_, next _ _ _ (.inl (by simp)), ?_⟩
        · have ok : Marker.Ok L ⟨p.bit, p.run, p.lits ++ w :: lits⟩ :=
            ⟨okp.1, by simp; omega, okp.2.2⟩
          cases ps with
          | nil => exact ok
          | cons q qs => exact ⟨ok, ⟨fun h0 => ⟨by simp, (hp.2.1.1 h0).2⟩, hp.2.1.2⟩, hp.2.2⟩
        · simp [Buf.items, itemsRev, Marker.items]
      · simp only [ha, ite_false] at hb
        split at hb
        · simp at hb
        rename_i hfit
        simp only [Option.some.injEq] at hb; subst hb
        refine ⟨⟨⟨by simp only; omega, o2, fun h0 => absurd h0 ha⟩,
          ⟨fun h0 => absurd h0 ha, fun _ h => by simp at h⟩, ?_⟩,
          next _ _ _ (.inr ⟨by omega, rfl, rfl⟩), ?_⟩
        · have ok : Marker.Ok L ⟨p.bit, p.run, p.lits ++ [w]⟩ :=
            ⟨okp.1, by simp; omega, okp.2.2⟩
          cases ps with
          | nil => exact ok
          | cons q qs => exact ⟨ok, ⟨fun h0 => ⟨by simp, (hp.2.1.1 h0).2⟩, hp.2.1.2⟩, hp.2.2⟩
        · simp [Buf.items, itemsRev, Marker.items]
    | nil =>
      simp only at hb
      split at hb
      · rename_i ha
        have h1 : run = 1 := by omega
        subst h1
        simp only [Option.some.injEq] at hb; subst hb
        refine ⟨⟨Nat.zero_le _, by simp; omega, by simp⟩, next _ _ _ (.inl (by simp)), ?_⟩
        simp [Buf.items, itemsRev, Marker.items]
      · rename_i ha
        simp only [Option.some.injEq] at hb; subst hb
        refine ⟨⟨⟨by simp only; omega, o2, fun h0 => absurd h0 ha⟩,
          ⟨fun h0 => absurd h0 ha, fun _ h => by simp at h⟩, Nat.zero_le _, hlp, by simp⟩,
          next _ _ _ (.inr ⟨by omega, rfl, rfl⟩), ?_⟩
        simp [Buf.items, itemsRev, Marker.items]
  | succ k =>
    -- the marker is shortened, which does not matter to the one before
    have short : ∀ l : List (BitVec W), l.length ≤ L.maxLit →
        ShapeFrom L ps ⟨bit, k + 1, l⟩ := by
      intro l hl'
      have ok : Marker.Ok L ⟨bit, k + 1, l⟩ := ⟨by simp only; omega, hl', by simp⟩
      cases ps with
      | nil => exact ok
      | cons p ps => exact ⟨ok, ⟨by simp, fun _ => hs.2.1.2 (by simp only; omega)⟩, hs.2.2⟩
    simp only [Nat.zero_lt_succ, decide_true, Bool.and_true, gt_iff_lt] at hb
    split at hb
    · rename_i ha
      simp only [Option.some.injEq] at hb; subst hb
      refine ⟨short _ (by simp; omega), next _ _ _ (.inl (by simp)), ?_⟩
      simp [Buf.items, Marker.items, ha]
    · rename_i ha
      simp only [Option.some.injEq] at hb; subst hb
      refine ⟨⟨⟨by simp only; omega, o2, fun h0 => absurd h0 ha⟩,
        ⟨fun h0 => absurd h0 ha, fun _ h => by simp at h⟩, short _ hlp⟩,
        next _ _ _ (.inr ⟨by omega, rfl, rfl⟩), ?_⟩
      simp [Buf.items, itemsRev, Marker.items]

theorem literalToRun_result {L : Limits W} {ps : List (Marker W)} {m : Marker W}
    {post : List (Marker W)} (hs : ShapeFrom L ps m) (hf : Follows L m post) {j : Nat}
    (hj : j < m.lits.length) (v : Bool) {r : Buf W × List (Marker W)}
    (hr : literalToRun L ps m post j v = some r) :
    Result L r (itemsRev ps ++ List.replicate m.run (fill m.bit, false) ++
      (m.lits.take j).map (·, true) ++ (fill v, false) ::
        ((m.lits.drop (j + 1)).map (·, true) ++ itemsOf post)) := by
  have hlp := L.litPos
  obtain ⟨bit, run, lits⟩ := m
  obtain ⟨o1, o2, o3⟩ := ShapeFrom.ok hs
  simp only at o1 o2 o3 hj ⊢
  have hl : lits.length ≠ L.maxLit := by
    intro h; simp [literalToRun, h] at hr
  simp only [literalToRun, hl, ite_false] at hr
  -- the run of `m` grows
  have grown : (j = 0 ∧ (run = 0 ∨ bit = v)) → ∀ (n : Nat) (l : List (BitVec W)), run < n → n ≤ L.maxRun →
      l.length ≤ L.maxLit → ShapeFrom L ps ⟨v, n, l⟩ := by
    intro hjoin n l h1 h2 h3
    have ok : Marker.Ok L ⟨v, n, l⟩ := ⟨h2, h3, fun h0 => by simp only at h0; omega⟩
    cases ps with
    | nil => exact ok
    | cons p ps =>
      refine ⟨ok, ⟨fun h0 => by simp only at h0; omega, fun _ hp => ?_⟩, hs.2.2⟩
      rcases hjoin.2 with h0 | rfl
      · have := (hs.2.1.1 h0).2; rw [hp] at this; simp at this; omega
      · by_cases h0 : run = 0
        · have := (hs.2.1.1 h0).2; rw [hp] at this; simp at this; omega
        · exact hs.2.1.2 (Nat.pos_of_ne_zero h0) hp
  -- `m` is cut, and a run follows
  have cut : ¬ (j = 0 ∧ (run = 0 ∨ bit = v)) → ∀ (n : Nat) (l : List (BitVec W)), 0 < n → n ≤ L.maxRun →
      l.length ≤ L.maxLit → ShapeFrom L (⟨bit, run, lits.take j⟩ :: ps) ⟨v, n, l⟩ := by
    intro hjoin n l h1 h2 h3
    have hne : ∀ h : lits.take j = [], j = 0 := by
      intro h; rcases List.take_eq_nil_iff.1 h with h | h
      · exact h
      · subst h; simp at hj
    refine ⟨⟨h2, h3, fun h0 => by simp only at h0; omega⟩,
      ⟨fun h0 => by simp only at h0; omega, fun _ hp => ?_⟩, ?_⟩
    · have hj0 := hne hp
      have h4 : run ≠ 0 := fun h => hjoin ⟨hj0, .inl h⟩
      exact ⟨Nat.pos_of_ne_zero h4, fun hb => absurd ⟨hj0, .inr hb⟩ hjoin⟩
    · have ok : Marker.Ok L ⟨bit, run, lits.take j⟩ := ⟨o1, by simp; omega, o3⟩
      cases ps with
      | nil => exact ok
      | cons p ps =>
        refine ⟨ok, ⟨fun h0 => ⟨fun h => hjoin ⟨hne h, .inl h0⟩, (hs.2.1.1 h0).2⟩, hs.2.1.2⟩, hs.2.2⟩
  -- the next marker is left alone
  have plain : (∀ n post', post = n :: post' → lits.length - j - 1 = 0 → n.bit ≠ v) →
      ∀ n, Follows L ⟨v, n + 1, lits.drop (j + 1)⟩ post := by
    intro hn n
    cases post with
    | nil => trivial
    | cons x post =>
      obtain ⟨h1, h2⟩ := link_full_or hf.2.1 hl
      refine ⟨hf.1, ⟨fun h0 => by omega, fun _ hd => ⟨by simp, fun hb => ?_⟩⟩, hf.2.2⟩
      have : lits.length - j - 1 = 0 := by
        have := List.drop_eq_nil_iff.1 hd; omega
      exact absurd hb.symm (hn x post rfl this)
  have plainCase : (∀ n post', post = n :: post' → lits.length - j - 1 = 0 → n.bit ≠ v) →
      (if (if decide (j = 0 ∧ (run = 0 ∨ bit = v)) = true then run else 0) ≥ L.maxRun then none
        else if decide (j = 0 ∧ (run = 0 ∨ bit = v)) = true then
          some ((⟨ps, ⟨v, run + 1, lits.drop 1⟩⟩ : Buf W), post)
        else some (⟨⟨bit, run, lits.take j⟩ :: ps, ⟨v, 1, lits.drop (j + 1)⟩⟩, post)) = some r →
      Result L r (itemsRev ps ++ List.replicate run (fill bit, false) ++
        (lits.take j).map (·, true) ++ (fill v, false) ::
          ((lits.drop (j + 1)).map (·, true) ++ itemsOf post)) := by
    intro hn hr
    have hrp := L.runPos
    by_cases hjoin : j = 0 ∧ (run = 0 ∨ bit = v)
    · simp only [decide_eq_true hjoin, ite_true] at hr
      split at hr
      · simp at hr
      rename_i hm
      simp only [Option.some.injEq] at hr; subst hr
      obtain ⟨hj0, hrun⟩ := hjoin
      subst hj0
      refine ⟨grown ⟨rfl, hrun⟩ _ _ (by omega) (by omega) (by simp; omega), plain hn run, ?_⟩
      rcases hrun with rfl | rfl <;> simp [Buf.items, Marker.items, List.replicate_succ']
    · simp only [decide_eq_false hjoin, Bool.false_eq_true, ite_false] at hr
      split at hr
      · simp at hr
      simp only [Option.some.injEq] at hr; subst hr
      refine ⟨cut hjoin _ _ (by omega) hrp (by simp; omega), plain hn 0, ?_⟩
      simp [Buf.items, itemsRev, Marker.items]
  cases post with
  | nil => exact plainCase (by simp) hr
  | cons n post =>
    simp only at hr
    split at hr
    · rename_i hc
      obtain ⟨ha, hb⟩ := hc
      obtain ⟨h1, h2⟩ := link_full_or hf.2.1 hl
      have hdrop : lits.drop (j + 1) = [] := List.drop_eq_nil_iff.2 (by omega)
      -- what follows `n` does not see the change of its run, which is not full
      have after : ∀ r', n.run < r' → (r' ≤ L.maxRun) → n.run ≠ L.maxRun →
          Follows L ⟨v, r', n.lits⟩ post := by
        intro r' h3 _ h4
        refine follows_change hf.2.2 fun x _ hx => ⟨hx.1, fun h5 h6 => ⟨by simp only; omega, fun h7 => ?_⟩⟩
        exact absurd ((hx.2 h5 h6).2 (hb.trans h7)) h4
      by_cases hjoin : j = 0 ∧ (run = 0 ∨ bit = v)
      · simp only [decide_eq_true hjoin, ite_true] at hr
        split at hr
        · simp at hr
        rename_i hm
        simp only [Option.some.injEq] at hr; subst hr
        obtain ⟨hj0, hrun⟩ := hjoin
        subst hj0
        refine ⟨grown ⟨rfl, hrun⟩ _ _ (by omega) (by omega) hf.1.2.1,
          after _ (by omega) (by omega) (by omega), ?_⟩
        rw [hdrop]
        obtain ⟨nb, nr, nl⟩ := n
        simp only at hb; subst hb
        have hrep : ∀ x : Item W, List.replicate (run + 1 + nr) x =
            List.replicate run x ++ x :: List.replicate nr x := by
          intro x; rw [← List.replicate_succ, List.replicate_append_replicate]; congr 1; omega
        simp only [Buf.items, Marker.items, itemsOf, hrep]
        rcases hrun with rfl | rfl <;> simp [Marker.items]
      · simp only [decide_eq_false hjoin, Bool.false_eq_true, ite_false] at hr
        split at hr
        · simp at hr
        rename_i hm
        simp only [Option.some.injEq] at hr; subst hr
        rw [hb]
        refine ⟨cut hjoin _ _ (by omega) (by omega) hf.1.2.1,
          after _ (by omega) (by omega) (by omega), ?_⟩
        rw [hdrop]
        simp [Buf.items, itemsRev, Marker.items, itemsOf, List.replicate_succ, hb]
    · rename_i hc
      exact plainCase (fun x post' e ha hb => by
        simp only [List.cons.injEq] at e; obtain ⟨rfl, _⟩ := e; exact hc ⟨ha, hb⟩) hr

/-! ### `replaceWord` -/

/-- Put markers before a buffer. -/
def frame (q : List (Marker W)) (b : Buf W) : Buf W := ⟨b.prev ++ q, b.cur⟩

theorem addItem_frame (L : Limits W) (q : List (Marker W)) (b : Buf W) (x : Item W) :
    addItem L (frame q b) x = frame q (addItem L b x) := by
  obtain ⟨ps, ⟨bit, run, lits⟩⟩ := b
  simp only [addItem, frame]
  rw [insertEmptyWord_eq, insertEmptyWord_eq, insertLiteralWord_eq, insertLiteralWord_eq]
  split <;> split <;> rfl

theorem addItems_frame (L : Limits W) (q : List (Marker W)) (b : Buf W) (l : List (Item W)) :
    addItems L (frame q b) l = frame q (addItems L b l) := by
  induction l generalizing b with
  | nil => rfl
  | cons x l ih => simp only [addItems, List.foldl_cons] at ih ⊢; rw [addItem_frame, ih]

theorem addMarker_eq (L : Limits W) (b : Buf W) (m : Marker W) :
    addMarker L b m = addItems L b m.items := by
  rw [addMarker, addStreamOfLiteralWords_eq, addStreamOfEmptyWords_eq, Marker.items, addItems_append]

/-- The first item of `s` starts a new marker, whether after an empty buffer or after `o`. -/
theorem addItem_link {L : Limits W} {os : List (Marker W)} {o s : Marker W} (h : Link L o s)
    {x : Item W} {l : List (Item W)} (e : s.items = x :: l) :
    addItem L (frame (o :: os) emptyBuf) x = addItem L ⟨os, o⟩ x := by
  have hlp := L.litPos
  have hrp := L.runPos
  obtain ⟨ob, or, ol⟩ := o
  obtain ⟨bit, run, lits⟩ := s
  cases run with
  | succ r =>
    simp [Marker.items, List.replicate_succ] at e
    obtain ⟨rfl, -⟩ := e
    rw [addItem_fill, addItem_fill, frame, emptyBuf, insertEmptyWord_eq, insertEmptyWord_eq,
      ite_eq_left ⟨rfl, .inl rfl, hrp⟩, ite_eq_right]
    · rfl
    · rintro ⟨h1, h2, h3⟩
      obtain ⟨h4, h5⟩ := h.2 (by simp) h1
      simp only at h4 h5
      have := h5 (h2.resolve_left (by omega)); omega
  | zero =>
    have hf := (h.1 rfl).2
    cases lits with
    | nil => simp [Marker.items] at e
    | cons w lits =>
      simp [Marker.items] at e
      obtain ⟨rfl, -⟩ := e
      simp only at hf
      rw [addItem_lit, addItem_lit, frame, emptyBuf, insertLiteralWord_eq, insertLiteralWord_eq,
        ite_eq_right (by simp; omega), ite_eq_left (by omega)]
      rfl

/-- Rebuilding markers apart from those before gives the same as appending after them. -/
theorem rebuild {L : Limits W} {before : List (Marker W)} {s : Marker W} (h : ShapeFrom L before s)
    {x : Item W} {l l' : List (Item W)} (e : s.items = x :: l) (hv : ∀ y ∈ x :: l', Valid y) :
    (frame before (addItems L emptyBuf (x :: l'))).Shape L ∧
    (frame before (addItems L emptyBuf (x :: l'))).items = itemsRev before ++ x :: l' := by
  cases before with
  | nil =>
    have : ∀ b : Buf W, frame [] b = b := by intro b; simp [frame]
    rw [this]
    exact ⟨shape_addItems (shape_empty L) _, by rw [items_addItems L _ hv]; rfl⟩
  | cons o os =>
    have hx : frame (o :: os) (addItems L emptyBuf (x :: l')) = addItems L ⟨os, o⟩ (x :: l') := by
      rw [← addItems_frame]
      simp only [addItems, List.foldl_cons]; rw [addItem_link h.2.1 e]
    rw [hx]
    exact ⟨shape_addItems (b := ⟨os, o⟩) h.2.2 _, by rw [items_addItems L _ hv]; rfl⟩

theorem absorb_spec (L : Limits W) (b : Buf W) (ms : List (Marker W)) :
    ∃ xs, ms = xs ++ (absorb L b ms).2 ∧ (absorb L b ms).1 = addItems L b (itemsOf xs) ∧
      ∀ n rest, (absorb L b ms).2 = n :: rest → canExtendWith L (absorb L b ms).1 n = false := by
  induction ms generalizing b with
  | nil => exact ⟨[], by simp [absorb, itemsOf, addItems]⟩
  | cons m ms ih =>
    rw [absorb]
    split
    · obtain ⟨xs, h1, h2, h3⟩ := ih (addMarker L b m)
      refine ⟨m :: xs, by rw [List.cons_append, ← h1], ?_, h3⟩
      rw [h2, addMarker_eq, ← addItems_append]; simp [itemsOf]
    · rename_i h
      refine ⟨[], rfl, rfl, fun n rest e => ?_⟩
      simp only [List.cons.injEq] at e; obtain ⟨rfl, _⟩ := e; simpa using h

theorem valid_items (m : Marker W) : ∀ x ∈ m.items, Valid x := by
  intro x hx
  rcases List.mem_append.1 hx with h | h
  · exact valid_run _ _ x h
  · exact valid_lits _ x h

theorem valid_itemsOf (ms : List (Marker W)) : ∀ x ∈ itemsOf ms, Valid x := by
  intro x hx
  obtain ⟨m, _, h⟩ := List.mem_flatMap.1 hx
  exact valid_items m x h

/-- The last marker of a nonempty buffer is not empty. -/
theorem cur_nonempty {L : Limits W} {b : Buf W} (h : b.Shape L) (hne : b.items ≠ []) :
    0 < b.cur.run ∨ b.cur.lits ≠ [] := by
  obtain ⟨ps, ⟨bit, run, lits⟩⟩ := b
  by_cases hr : run = 0
  · right
    cases ps with
    | nil => rintro h'; simp only at h'; subst hr h'; simp [Buf.items, itemsRev, Marker.items] at hne
    | cons p ps => exact (h.2.1.1 hr).1
  · exact .inl (Nat.pos_of_ne_zero hr)

/-- Rebuild the items `x :: l'`, starting as the marker `s` does, then absorb what follows. -/
theorem rebuild_absorb {L : Limits W} {before : List (Marker W)} {s c : Marker W}
    {post : List (Marker W)} (h : ShapeFrom L before s) (hf : Follows L c post)
    {x : Item W} {l l' : List (Item W)} (e : s.items = x :: l) (hv : ∀ y ∈ x :: l', Valid y) :
    Result L (frame before (absorb L (addItems L emptyBuf (x :: l')) post).1,
        (absorb L (addItems L emptyBuf (x :: l')) post).2)
      (itemsRev before ++ x :: l' ++ itemsOf post) := by
  obtain ⟨xs, h1, h2, h3⟩ := absorb_spec L (addItems L emptyBuf (x :: l')) post
  generalize absorb L (addItems L emptyBuf (x :: l')) post = r at *
  obtain ⟨p, rest⟩ := r
  simp only at h1 h2 h3 ⊢
  rw [← addItems_append, List.cons_append] at h2
  obtain ⟨g1, g2⟩ := rebuild h (l' := l' ++ itemsOf xs) e (by
    intro y hy
    rw [← List.cons_append] at hy
    rcases List.mem_append.1 hy with hy | hy
    · exact hv y hy
    · exact valid_itemsOf _ y hy)
  rw [← h2] at g1 g2
  refine ⟨g1, ?_, by rw [g2, h1]; simp [itemsOf]⟩
  cases rest with
  | nil => trivial
  | cons n rest =>
    subst h1
    obtain ⟨c', hn⟩ := follows_append hf
    have hx := h3 n rest rfl
    have hc := cur_nonempty g1 (by rw [g2]; simp)
    have ho := ShapeFrom.ok g1
    refine ⟨hn.1, ⟨fun h0 => ⟨(hn.2.1.1 h0).1, ?_⟩, fun h0 hl => ?_⟩, hn.2.2⟩
    · simp [canExtendWith, h0] at hx
      exact Nat.le_antisymm ho.2.1 hx
    · refine ⟨hc.resolve_right (fun h => h hl), fun hb => ?_⟩
      have hl' : p.cur.lits = [] := hl
      have hb' : p.cur.bit = n.bit := hb
      simp [canExtendWith, Nat.ne_of_gt h0, hl', hb'] at hx
      exact Nat.le_antisymm ho.1 hx

/-- The items of a marker, with the one of index `k` replaced. -/
theorem replaceWord_result {L : Limits W} {ps : List (Marker W)} {m : Marker W}
    {post : List (Marker W)} (hs : ShapeFrom L ps m) (hf : Follows L m post) {k : Nat}
    {A B : List (Item W)} {y : Item W} (e : m.items = A ++ y :: B) (hk : A.length = k) (w : BitVec W) :
    Result L (replaceWord L ps m post k w)
      (itemsRev ps ++ A ++ (w, !clean w) :: (B ++ itemsOf post)) := by
  -- the buffer `packed`, before absorbing what follows
  have core : ∀ start : Buf W,
      (if k < m.run then
        addStreamOfLiteralWords L (addStreamOfEmptyWords L
          (addWord L (addStreamOfEmptyWords L start m.bit k) w) m.bit (m.run - k - 1)) m.lits
      else
        addStreamOfLiteralWords L (addWord L (addStreamOfLiteralWords L
          (addStreamOfEmptyWords L start m.bit m.run) (m.lits.take (k - m.run))) w)
          (m.lits.drop (k - m.run + 1))) = addItems L start (A ++ (w, !clean w) :: B) := by
    intro start
    have one : ∀ b : Buf W, addItem L b (w, !clean w) = addItems L b [(w, !clean w)] := fun _ => rfl
    split
    · rename_i hlt
      have e' := e
      rw [Marker.items, run_split m.bit hlt, List.append_assoc, List.cons_append] at e'
      obtain ⟨rfl, e2⟩ := List.append_inj e' (by simp [hk])
      simp only [List.cons.injEq] at e2; obtain ⟨-, rfl⟩ := e2
      simp only [addStreamOfLiteralWords_eq, addStreamOfEmptyWords_eq, addWord_eq, one,
        ← addItems_append]
      simp
    · rename_i hge
      have hlen : k < m.run + m.lits.length := by
        have := congrArg List.length e; simp [Marker.items] at this; omega
      have hj : k - m.run < m.lits.length := by omega
      have e' := e
      rw [Marker.items] at e'
      conv at e' => lhs; rw [← List.take_append_drop (k - m.run) m.lits, List.drop_eq_getElem_cons hj]
      rw [List.map_append, List.map_cons, ← List.append_assoc] at e'
      obtain ⟨rfl, e2⟩ := List.append_inj e' (by simp; omega)
      simp only [List.cons.injEq] at e2; obtain ⟨-, rfl⟩ := e2
      simp only [addStreamOfLiteralWords_eq, addStreamOfEmptyWords_eq, addWord_eq, one,
        ← addItems_append]
      simp
  have vA : ∀ x ∈ A, Valid x := fun x hx => valid_items m x (by rw [e]; simp [hx])
  have vB : ∀ x ∈ B, Valid x := fun x hx => valid_items m x (by rw [e]; simp [hx])
  have vN : ∀ x ∈ A ++ (w, !clean w) :: B, Valid x := by
    intro x hx
    simp only [List.mem_append, List.mem_cons] at hx
    rcases hx with hx | rfl | hx
    · exact vA x hx
    · exact valid_good w
    · exact vB x hx
  -- when we start from `m` itself
  have direct : ∀ ps' : List (Marker W), ShapeFrom L ps' m → (k ≠ 0 ∨ ps' = []) →
      Result L (frame ps' (absorb L (addItems L emptyBuf (A ++ (w, !clean w) :: B)) post).1,
          (absorb L (addItems L emptyBuf (A ++ (w, !clean w) :: B)) post).2)
        (itemsRev ps' ++ A ++ (w, !clean w) :: (B ++ itemsOf post)) := by
    intro ps' hs' hc
    cases A with
    | cons a A =>
      have := rebuild_absorb hs' hf (x := a) (l := A ++ y :: B) (l' := A ++ (w, !clean w) :: B) e vN
      simpa using this
    | nil =>
      have hp : ps' = [] := hc.resolve_left (by simpa using hk.symm)
      subst hp
      -- nothing before: any starting marker will do
      have hsh : ShapeFrom L [] (⟨clean w && decide (w ≠ 0#W), if clean w then 1 else 0,
          if clean w then [] else [w]⟩ : Marker W) := by
        have := L.runPos; have := L.litPos
        by_cases h : clean w = true <;> simp [ShapeFrom, Marker.Ok, h] <;> omega
      have he : (⟨clean w && decide (w ≠ 0#W), if clean w then 1 else 0,
          if clean w then [] else [w]⟩ : Marker W).items = [(w, !clean w)] := by
        by_cases h : clean w = true
        · have := clean_eq_fill h
          simp only [Marker.items, h, ite_true, Bool.true_and]; rw [← this]; rfl
        · simp [Marker.items, h]
      have := rebuild_absorb hsh hf he vN
      simpa using this
  cases k with
  | succ k =>
    have := direct ps hs (.inl (by simp))
    rw [← core] at this
    simpa only [replaceWord, frame] using this
  | zero =>
    have hA : A = [] := List.length_eq_zero_iff.1 hk
    cases ps with
    | nil =>
      have := direct [] hs (.inr rfl)
      rw [← core] at this
      simpa only [replaceWord, frame] using this
    | cons p ps =>
      subst hA
      have hne : p.items ≠ [] := by
        intro h0
        have h1 : p.run = 0 ∧ p.lits = [] := by simpa [Marker.items] using h0
        have hlp := L.litPos
        by_cases hr : m.run = 0
        · have := (hs.2.1.1 hr).2; rw [h1.2] at this; simp at this; omega
        · have := (hs.2.1.2 (Nat.pos_of_ne_zero hr) h1.2).1; omega
      obtain ⟨x, l, hx⟩ := List.exists_cons_of_ne_nil hne
      have := rebuild_absorb hs.2.2 hf (l' := l ++ (w, !clean w) :: B) hx (by
        intro z hz
        rw [← List.cons_append, ← hx] at hz
        rcases List.mem_append.1 hz with hz | hz
        · exact valid_items p z hz
        · exact vN z hz)
      have hstart : addItems L emptyBuf (x :: (l ++ (w, !clean w) :: B)) =
          addItems L (addMarker L emptyBuf p) ([] ++ (w, !clean w) :: B) := by
        rw [addMarker_eq, hx, ← addItems_append]; rfl
      rw [hstart, ← core] at this
      simp only [replaceWord, frame] at this ⊢
      have hi : itemsRev (p :: ps) = itemsRev ps ++ x :: l := by simp [itemsRev, hx]
      rw [hi]
      simpa using this

/-! ### `set(i)` and `clear(i)` -/

theorem getLsbD_updateWord (L : Limits W) (w : BitVec W) (i : Nat) (v : Bool) (j : Nat) (hj : j < W) :
    (updateWord w i v).getLsbD j = if j = i % W then v else w.getLsbD j := by
  have hb := getLsbD_bitWord L i j
  cases v
  · simp only [updateWord, Bool.false_eq_true, ite_false, BitVec.getLsbD_and, BitVec.getLsbD_not, hb]
    by_cases h : j = i % W <;> simp only [h, hj] <;> simp <;> omega
  · simp only [updateWord, ite_true, BitVec.getLsbD_or, hb]
    by_cases h : j = i % W <;> simp [h]

theorem update_fill_same (L : Limits W) (i : Nat) (v : Bool) : updateWord (fill v : BitVec W) i v = fill v := by
  apply BitVec.eq_of_getLsbD_eq
  intro j hj
  rw [getLsbD_updateWord L _ _ _ _ hj]
  cases v <;> simp [fill, hj]

theorem update_fill (i : Nat) (v : Bool) :
    updateWord (fill (!v) : BitVec W) i v = if v then bitWord W i else ~~~ bitWord W i := by
  cases v <;> simp [updateWord, fill]

theorem clean_update_fill (L : Limits W) (i : Nat) (v : Bool) :
    clean (if v then bitWord W i else ~~~ bitWord W i) = false := by
  cases v <;> simp [clean_not, clean_bitWord L]

/-- If a word becomes 0 or ~0 by setting a bit to `v`, all its bits are `v`. -/
theorem clean_update {L : Limits W} {w : BitVec W} {i : Nat} {v : Bool}
    (h : clean (updateWord w i v) = true) : updateWord w i v = fill v := by
  have hW := L.width
  have hi := Nat.mod_lt i (show W > 0 by omega)
  have := getLsbD_updateWord L w i v (i % W) hi
  rw [ite_eq_left rfl, clean_eq_fill h] at this
  rw [clean_eq_fill h]
  generalize decide (updateWord w i v ≠ 0#W) = u at this ⊢
  cases u <;> cases v <;> simp [fill, hi] at this ⊢

theorem setInMarker_result {L : Limits W} {ps : List (Marker W)} {m : Marker W}
    {post : List (Marker W)} (hs : ShapeFrom L ps m) (hf : Follows L m post) {k : Nat} (i : Nat)
    (v partialWord : Bool) {A B : List (Item W)} {y : Item W} (e : m.items = A ++ y :: B)
    (hk : A.length = k) (hy : y.2 = if partialWord then true else !clean y.1) :
    ∃ tag, tag = (if partialWord then true else !clean (updateWord y.1 i v)) ∧
      Result L (setInMarker L ps m post k i v partialWord)
        (itemsRev ps ++ A ++ (updateWord y.1 i v, tag) :: (B ++ itemsOf post)) := by
  refine ⟨_, rfl, ?_⟩
  have same : itemsRev ps ++ A ++ y :: (B ++ itemsOf post) = (Buf.mk ps m).items ++ itemsOf post := by
    simp [Buf.items, e]
  simp only [setInMarker]
  split
  · -- the word is in the run
    rename_i hlt
    have e' := e
    rw [Marker.items, run_split m.bit hlt, List.append_assoc, List.cons_append] at e'
    obtain ⟨hA, e2⟩ := List.append_inj e' (by simp [hk])
    simp only [List.cons.injEq] at e2
    obtain ⟨rfl, hB⟩ := e2
    have hpw : partialWord = false := by cases partialWord <;> simp at hy ⊢
    subst hpw
    split
    · rename_i hne
      have hb : m.bit = !v := by cases h : m.bit <;> cases v <;> simp_all
      have hcl := clean_update_fill L i v
      simp only [hb, update_fill, Bool.false_eq_true, ite_false, hcl, Bool.not_false]
      split
      · rename_i b hsplit
        have := splitRun_result hs hf hlt _ hsplit
        rw [← hA, ← hB]; simpa using this
      · have := replaceWord_result hs hf e hk (if v then bitWord W i else ~~~ bitWord W i)
        simpa [hcl] using this
    · rename_i hne
      have hb : m.bit = v := by simpa using hne
      rw [hb] at e hy same ⊢
      simp only [update_fill_same L, Bool.false_eq_true, ite_false, clean_fill, Bool.not_true]
      exact ⟨hs, hf, same.symm⟩
  · -- the word is a literal
    rename_i hge
    have hlen : k < m.run + m.lits.length := by
      have := congrArg List.length e; simp [Marker.items] at this; omega
    have hj : k - m.run < m.lits.length := by omega
    have e' := e
    rw [Marker.items] at e'
    conv at e' => lhs; rw [← List.take_append_drop (k - m.run) m.lits, List.drop_eq_getElem_cons hj]
    rw [List.map_append, List.map_cons, ← List.append_assoc] at e'
    obtain ⟨hA, e2⟩ := List.append_inj e' (by simp; omega)
    simp only [List.cons.injEq] at e2
    obtain ⟨hyw, hB⟩ := e2
    have hold : m.lits.getD (k - m.run) 0#W = y.1 := by rw [← hyw]; simp [List.getD, hj]
    have hy2 : y.2 = true := by rw [← hyw]
    simp only [hold]
    split
    · rename_i hc
      have htag : (if partialWord then true else !clean (updateWord y.1 i v)) = true := by
        cases hp : partialWord
        · simp only [hp, Bool.false_eq_true, or_false] at hc
          rcases hc with hc | hc
          · simp [hc]
          · rw [hc]; simp [hp, hy2] at hy; simp [hy]
        · rfl
      rw [htag]
      refine ⟨?_, ?_, ?_⟩
      · have ok := ShapeFrom.ok hs
        have hok : Marker.Ok L { m with lits := m.lits.set (k - m.run) (updateWord y.1 i v) } :=
          ⟨ok.1, by simpa using ok.2.1, ok.2.2⟩
        cases ps with
        | nil => exact hok
        | cons p ps =>
          exact ⟨hok, ⟨fun h0 => ⟨by simpa using (hs.2.1.1 h0).1, (hs.2.1.1 h0).2⟩, hs.2.1.2⟩, hs.2.2⟩
      · exact follows_change hf fun n _ hn =>
          ⟨fun h0 => by simpa using hn.1 h0, fun h0 hl => hn.2 h0 (by simpa using hl)⟩
      · rw [← hA, ← hB]
        simp [Buf.items, Marker.items, List.set_eq_take_append_cons_drop, hj]
    · rename_i hc
      simp only [not_or, Bool.not_eq_false, Bool.not_eq_true] at hc
      obtain ⟨hcl, -, hp⟩ := hc
      have hfill := clean_update (L := L) hcl
      simp only [hp, Bool.false_eq_true, ite_false, hcl, Bool.not_true]
      split
      · rename_i r hr
        have := literalToRun_result hs hf hj v hr
        rw [hfill, ← hA, ← hB]; simpa using this
      · have := replaceWord_result hs hf e hk (updateWord y.1 i v)
        simpa [hcl] using this

theorem locateAndSet_result {L : Limits W} (i : Nat) (v partialWord : Bool) :
    ∀ (post ps : List (Marker W)) (m : Marker W) (k : Nat), ShapeFrom L ps m → Follows L m post →
    ∀ (A B : List (Item W)) (y : Item W), m.items ++ itemsOf post = A ++ y :: B → A.length = k →
    (y.2 = if partialWord then true else !clean y.1) →
    (locateAndSet L i v partialWord ps m post k).Shape L ∧
    (locateAndSet L i v partialWord ps m post k).items = itemsRev ps ++ A ++
      (updateWord y.1 i v, if partialWord then true else !clean (updateWord y.1 i v)) :: B := by
  intro post
  induction post with
  | nil =>
    intro ps m k hs hf A B y e hk hy
    have hlen : m.items.length = m.run + m.lits.length := by simp [Marker.items]
    have hlt : k < m.run + m.lits.length := by
      have := congrArg List.length e; simp [itemsOf] at this; omega
    rw [locateAndSet, ite_eq_left hlt]
    obtain ⟨tag, rfl, h1, h2, h3⟩ := setInMarker_result hs hf i v partialWord
      (by simpa [itemsOf] using e) hk hy
    refine ⟨shape_pushAll h1 h2, ?_⟩
    rw [items_pushAll, h3]; simp [itemsOf]
  | cons n post ih =>
    intro ps m k hs hf A B y e hk hy
    have hlen : m.items.length = m.run + m.lits.length := by simp [Marker.items]
    rw [locateAndSet]
    split
    · rename_i hlt
      -- the item is in `m`
      have hm : m.items = A ++ y :: m.items.drop (k + 1) := by
        have h1 : A = m.items.take k := by
          have := congrArg (List.take k) e
          rw [List.take_append_of_le_length (by omega), List.take_left' hk] at this; exact this.symm
        have h2 : y = m.items[k]'(by omega) := by
          have : (m.items ++ itemsOf (n :: post))[k]? = (A ++ y :: B)[k]? := by rw [e]
          rw [List.getElem?_append_left (by omega), List.getElem?_append_right (by omega)] at this
          simp [hk, show k < m.items.length by omega] at this; exact this.symm
        rw [h1, h2, ← List.drop_eq_getElem_cons, List.take_append_drop]
      have hB : B = m.items.drop (k + 1) ++ itemsOf (n :: post) := by
        have e' := e
        rw [hm, List.append_assoc, List.cons_append] at e'
        have := List.append_cancel_left e'
        simpa using this.symm
      obtain ⟨tag, rfl, h1, h2, h3⟩ := setInMarker_result hs hf i v partialWord hm hk hy
      refine ⟨shape_pushAll h1 h2, ?_⟩
      rw [items_pushAll, h3, ← hB]
    · rename_i hge
      -- skip `m`
      have hA : A = m.items ++ A.drop (m.run + m.lits.length) := by
        have := congrArg (List.take m.items.length) e
        rw [List.take_left, List.take_append_of_le_length (by omega)] at this
        rw [← hlen]
        conv => rhs; rw [this]
        rw [List.length_take, Nat.min_eq_left (by omega)]
        exact (List.take_append_drop _ _).symm
      have e' : n.items ++ itemsOf post = A.drop (m.run + m.lits.length) ++ y :: B := by
        rw [hA, List.append_assoc] at e
        have := List.append_cancel_left e
        simpa [itemsOf] using this
      have := ih (m :: ps) n (k - (m.run + m.lits.length)) ⟨hf.1, hf.2.1, hs⟩ hf.2.2
        _ B y e' (by simp; omega) hy
      refine ⟨this.1, ?_⟩
      rw [this.2]
      conv => rhs; rw [hA]
      simp [itemsRev]

/-- **`set(i)` and `clear(i)` within the bitmap keep the canonical form**, and change only
bit `i`. -/
theorem setInPlace_canonical {L : Limits W} {b : Bitmap W} (h : b.Canonical L) {i : Nat}
    (hi : i < b.size) (v : Bool) :
    (set L b i v).Canonical L ∧ (set L b i v).size = b.size ∧
    ∀ j < b.size, (set L b i v).get j = if j = i then v else b.get j := by
  have hW := L.width
  have hiw := (lt_iff_words L i b.size).1 hi
  have him := Nat.mod_lt i (show W > 0 by omega)
  have ⟨sh, T, t, e, g, l, ht⟩ := h
  have hlen : i / W < b.buf.items.length := by
    rw [e]
    by_cases hs : b.size % W = 0
    · simp; omega
    · rw [ite_eq_right hs] at ht; obtain ⟨w, rfl, -⟩ := ht; simp; omega
  -- split the items at the word that changes
  obtain ⟨A, B, y, hsp, hA⟩ : ∃ A B y, b.buf.items = A ++ y :: B ∧ A.length = i / W :=
    ⟨b.buf.items.take (i / W), b.buf.items.drop (i / W + 1), b.buf.items[i / W],
      by rw [← List.drop_eq_getElem_cons, List.take_append_drop], by simp; omega⟩
  generalize hpw : decide (i / W = b.size / W) = pw
  have hy : y.2 = if pw then true else !clean y.1 := by
    have hyi : (T ++ t)[i / W]? = some y := by
      rw [← e, hsp, List.getElem?_append_right (by omega)]; simp [hA]
    by_cases hq : i / W = b.size / W
    · have hs : b.size % W ≠ 0 := by omega
      rw [ite_eq_right hs] at ht; obtain ⟨w, rfl, -⟩ := ht
      rw [List.getElem?_append_right (by omega)] at hyi
      simp [show i / W - T.length = 0 by omega] at hyi
      simp [← hpw, hq, ← hyi]
    · rw [List.getElem?_append_left (by omega)] at hyi
      have := g y (List.mem_of_getElem? hyi)
      simp [← hpw, hq, this]
  obtain ⟨m, post, hmk⟩ : ∃ m post, b.buf.prev.reverse ++ [b.buf.cur] = m :: post :=
    List.exists_cons_of_ne_nil (by simp)
  obtain ⟨hok, hfol⟩ := shape_split sh [] trivial m post hmk
  have hit : m.items ++ itemsOf post = b.buf.items := by
    have : itemsOf (m :: post) = b.buf.items := by
      rw [← hmk, itemsOf, List.flatMap_append]
      have := itemsOf_reverse b.buf.prev
      rw [itemsOf] at this; rw [this]; simp [Buf.items]
    rw [← this]; simp [itemsOf]
  have hset : set L b i v = ⟨b.size, locateAndSet L i v pw [] m post (i / W)⟩ := by
    simp only [set, hi, ite_true, hmk, hpw]
  obtain ⟨r1, r2⟩ := locateAndSet_result (L := L) i v pw post [] m (i / W) hok hfol A B y
    (hit.trans hsp) hA hy
  rw [hset]
  simp only [itemsRev, List.nil_append] at r2
  refine ⟨⟨r1, ?_⟩, rfl, ?_⟩
  · simp only [r2]
    -- the same split into complete words and partial word
    have hset' : A ++ (updateWord y.1 i v, if pw then true else !clean (updateWord y.1 i v)) :: B =
        (T ++ t).set (i / W) (updateWord y.1 i v, if pw then true else !clean (updateWord y.1 i v)) := by
      rw [← e, hsp, ← hA, List.set_append_right _ _ (Nat.le_refl _)]; simp
    rw [hset']
    by_cases hq : i / W = b.size / W
    · have hs : b.size % W ≠ 0 := by omega
      rw [ite_eq_right hs] at ht; obtain ⟨w, rfl, mw⟩ := ht
      have hyw : y = (w, true) := by
        have : (T ++ [(w, true)])[i / W]? = some y := by
          rw [← e, hsp, List.getElem?_append_right (by omega)]; simp [hA]
        rw [List.getElem?_append_right (by omega)] at this
        simp [show i / W - T.length = 0 by omega] at this; exact this.symm
      refine ⟨T, [(updateWord w i v, true)], ?_, g, l, ?_⟩
      · rw [List.set_append_right _ _ (by omega)]
        simp [← hpw, hq, hyw, show b.size / W - T.length = 0 by omega]
      · rw [ite_eq_right hs]
        refine ⟨updateWord w i v, rfl, mask_of_bits L ?_⟩
        intro j hj
        by_cases hjw : j < W
        · rw [getLsbD_updateWord L _ _ _ _ hjw, ite_eq_right (by omega)]; exact masked_bit L mw hj
        · exact BitVec.getLsbD_of_ge _ _ (by omega)
    · refine ⟨T.set (i / W) _, t, List.set_append_left _ _ (by omega), ?_, by simpa using l, ht⟩
      intro x hx
      rcases List.mem_or_eq_of_mem_set hx with hx | rfl
      · exact g x hx
      · simp [← hpw, hq]
  · intro j hj
    simp only [Bitmap.get, r2, hsp]
    by_cases hq : j / W = i / W
    · have hjw := Nat.mod_lt j (show W > 0 by omega)
      rw [bitAt_right (by omega), bitAt_right (by omega), getLsbD_updateWord L _ _ _ _ hjw]
      have : j % W = i % W ↔ j = i := by
        have h1 := Nat.div_add_mod j W
        have h2 := Nat.div_add_mod i W
        rw [hq] at h1
        constructor <;> intro h
        · omega
        · rw [h]
      simp [this]
    · have hne : j ≠ i := by rintro rfl; exact hq rfl
      rw [ite_eq_right hne]
      simp only [bitAt, List.getD, List.map_append, List.map_cons]
      by_cases h1 : j / W < A.length
      · rw [List.getElem?_append_left (by simpa using h1), List.getElem?_append_left (by simpa using h1)]
      · rw [List.getElem?_append_right (by simp; omega), List.getElem?_append_right (by simp; omega)]
        obtain ⟨d, hd⟩ : ∃ d, j / W - (A.map Prod.fst).length = d + 1 :=
          ⟨j / W - A.length - 1, by simp; omega⟩
        rw [hd]; simp

/-- **`set(i)` and `clear(i)` always keep the canonical form.** -/
theorem set_canonical {L : Limits W} {b : Bitmap W} (h : b.Canonical L) (i : Nat) (v : Bool) :
    (set L b i v).Canonical L := by
  by_cases hi : i < b.size
  · exact (setInPlace_canonical h hi v).1
  · cases v
    · simp only [set, hi, ite_false, Bool.false_eq_true]
      exact (setSizeInBits_canonical h (by omega) false).1
    · simp only [set, hi, ite_false, ite_true]
      exact (extendAndSet_canonical h (by omega)).1

end Ewah
