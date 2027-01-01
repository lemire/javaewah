/-
A model of the EWAH buffer and of the Java code that writes to it.

The model is parameterized by the word width `W` and by the capacity of a marker
word, so it covers both `EWAHCompressedBitmap` (W = 64, runs up to 2^32-1,
literals up to 2^31-1) and `EWAHCompressedBitmap32` (W = 32, 2^16-1, 2^15-1).
Names follow the Java methods.
-/
namespace Ewah

/-- Word width and marker capacities. -/
structure Limits (W : Nat) where
  maxRun : Nat
  maxLit : Nat
  width : 1 < W
  runPos : 0 < maxRun
  litPos : 0 < maxLit

def limits64 : Limits 64 := ⟨2 ^ 32 - 1, 2 ^ 31 - 1, by decide, by decide, by decide⟩
def limits32 : Limits 32 := ⟨2 ^ 16 - 1, 2 ^ 15 - 1, by decide, by decide, by decide⟩

/-- A marker word (running bit, running length) with the literal words after it.
The number of literal words is `lits.length`. -/
structure Marker (W : Nat) where
  bit : Bool
  run : Nat
  lits : List (BitVec W)
deriving DecidableEq

/-- The buffer. `cur` is the marker at `rlw.position`; `prev` holds the earlier
markers, most recent first. Equal values mean equal words in the Java buffer
and equal `rlw.position`. -/
structure Buf (W : Nat) where
  prev : List (Marker W)
  cur : Marker W
deriving DecidableEq

structure Bitmap (W : Nat) where
  size : Nat
  buf : Buf W
deriving DecidableEq

variable {W : Nat}

/-- The word that a run of `v` stands for: 0 or ~0. -/
def fill (v : Bool) : BitVec W := if v then BitVec.allOnes W else 0#W

/-- `isEmptyWord` -/
def clean (w : BitVec W) : Bool := w = 0#W || w = BitVec.allOnes W

def emptyBuf : Buf W := ⟨[], ⟨false, 0, []⟩⟩

/-! ### Appending words -/

/-- `buffer.push_back(marker); rlw.position = ...` -/
def Buf.push (b : Buf W) (m : Marker W) : Buf W := ⟨b.cur :: b.prev, m⟩

/-- `insertEmptyWord` -/
def insertEmptyWord (L : Limits W) (b : Buf W) (v : Bool) : Buf W :=
  let bit := if b.cur.lits = [] ∧ b.cur.run = 0 then v else b.cur.bit
  if b.cur.lits = [] ∧ bit = v ∧ b.cur.run < L.maxRun then
    { b with cur := ⟨bit, b.cur.run + 1, b.cur.lits⟩ }
  else b.push ⟨v, 1, []⟩

/-- `insertLiteralWord` -/
def insertLiteralWord (L : Limits W) (b : Buf W) (w : BitVec W) : Buf W :=
  if b.cur.lits.length ≥ L.maxLit then b.push ⟨false, 0, [w]⟩
  else { b with cur := { b.cur with lits := b.cur.lits ++ [w] } }

/-- `addWord` -/
def addWord (L : Limits W) (b : Buf W) (w : BitVec W) : Buf W :=
  if w = 0#W then insertEmptyWord L b false
  else if w = BitVec.allOnes W then insertEmptyWord L b true
  else insertLiteralWord L b w

/-- The trailing `while` and `if` of `fastaddStreamOfEmptyWords`. -/
def pushRuns (L : Limits W) (b : Buf W) (v : Bool) (n : Nat) : Buf W :=
  if n ≥ L.maxRun then pushRuns L (b.push ⟨v, L.maxRun, []⟩) v (n - L.maxRun)
  else if n > 0 then b.push ⟨v, n, []⟩
  else b
termination_by n
decreasing_by have := L.runPos; omega

/-- `addStreamOfEmptyWords` -/
def addStreamOfEmptyWords (L : Limits W) (b : Buf W) (v : Bool) (n : Nat) : Buf W :=
  if n = 0 then b
  else
    let b :=
      if b.cur.bit ≠ v ∧ b.cur.run = 0 ∧ b.cur.lits = [] then { b with cur := { b.cur with bit := v } }
      else if b.cur.lits ≠ [] ∨ b.cur.bit ≠ v then b.push ⟨v, 0, []⟩
      else b
    let canAdd := if n < L.maxRun - b.cur.run then n else L.maxRun - b.cur.run
    pushRuns L { b with cur := { b.cur with run := b.cur.run + canAdd } } v (n - canAdd)

/-- `addStreamOfLiteralWords` -/
def addStreamOfLiteralWords (L : Limits W) (b : Buf W) (ws : List (BitVec W)) : Buf W :=
  if ws = [] then b
  else
    let canAdd := min ws.length (L.maxLit - b.cur.lits.length)
    let c : Buf W := { b with cur := { b.cur with lits := b.cur.lits ++ ws.take canAdd } }
    if ws.drop canAdd = [] then c
    else addStreamOfLiteralWords L (c.push ⟨false, 0, []⟩) (ws.drop canAdd)
termination_by (ws.length, b.cur.lits.length)
decreasing_by
  rename_i h _
  have h1 := L.litPos
  have h2 : 0 < ws.length := List.length_pos_iff.2 h
  simp only [Buf.push, List.length_drop, List.length_nil, Prod.lex_def]
  omega

/-- `writeLiteralWords`: copies a block of literal words at the end of a buffer, where leading
and trailing ones may be 0 or ~0. Blocks before the end of the buffer are copied with
`addStreamOfLiteralWords` (`andNot` uses this function for all blocks). -/
def writeLiteralWords (L : Limits W) (b : Buf W) (ws : List (BitVec W)) : Buf W :=
  let rest := ws.dropWhile clean
  let tail := (rest.reverse.takeWhile clean).reverse
  let middle := (rest.reverse.dropWhile clean).reverse
  tail.foldl (addWord L) (addStreamOfLiteralWords L ((ws.takeWhile clean).foldl (addWord L) b) middle)

/-! ### The last word -/

/-- Number of words needed for `size` bits. -/
def totalWords (W size : Nat) : Nat := (size + W - 1) / W

/-- The bits of the last partial word that are in use. -/
def tailMask (W size : Nat) : BitVec W := BitVec.allOnes W >>> (W - size % W)

/-- Drop the last literal word and decrement the literal count. -/
def Buf.dropLit (b : Buf W) : Buf W := { b with cur := { b.cur with lits := b.cur.lits.dropLast } }

/-- Update the last literal word (`orLastWord`, `andLastWord`). -/
def Buf.mapLast (b : Buf W) (f : BitVec W → BitVec W) : Buf W :=
  match b.cur.lits.getLast? with
  | none => b
  | some w => { b with cur := { b.cur with lits := b.cur.lits.dropLast ++ [f w] } }

/-- `packLastLiteralWord` -/
def packLastLiteralWord (L : Limits W) (b : Buf W) : Buf W :=
  match b.cur.lits.getLast? with
  | none => b
  | some w => if clean w then insertEmptyWord L b.dropLit (w ≠ 0#W) else b

/-- `lastEmptyWordToLiteral`; `mask` has the bits in use -/
def lastEmptyWordToLiteral (L : Limits W) (b : Buf W) (mask : BitVec W) : Buf W :=
  let c : Buf W :=
    if b.cur.run > 1 then { b with cur := { b.cur with run := b.cur.run - 1 } }
    else match b.prev with
      | [] => emptyBuf
      | m :: ms => ⟨ms, m⟩
  insertLiteralWord L c (if b.cur.run > 0 ∧ b.cur.bit then mask else 0#W)

/-- `setSizeInBitsWithinLastWord`, when the number of words does not change -/
def setSizeInBitsWithinLastWord (L : Limits W) (b : Bitmap W) (size : Nat) : Bitmap W :=
  ⟨size,
    if size % W = 0 then packLastLiteralWord L b.buf
    else if b.buf.cur.lits ≠ [] then b.buf.mapLast (· &&& tailMask W size)
    else lastEmptyWordToLiteral L b.buf (tailMask W size)⟩

/-- The first half of `setSizeInBits`: fill the last word. -/
def fillLastWord (L : Limits W) (b : Bitmap W) (size : Nat) (v : Bool) : Bitmap W :=
  let used := b.size % W
  if used = 0 then b
  else
    let c := if b.buf.cur.lits = [] then lastEmptyWordToLiteral L b.buf (tailMask W b.size) else b.buf
    let n := min (W - used) (size - b.size)
    let c := if v then c.mapLast (· ||| ((BitVec.allOnes W >>> (W - n)) <<< used)) else c
    ⟨b.size + n, if (b.size + n) % W = 0 then packLastLiteralWord L c else c⟩

/-- `setSizeInBits` -/
def setSizeInBits (L : Limits W) (b : Bitmap W) (size : Nat) (v : Bool) : Bitmap W :=
  if size ≤ b.size then b
  else
    let c := fillLastWord L b size v
    let words := size / W - c.size / W
    let d := addStreamOfEmptyWords L c.buf v words
    ⟨size, if c.size + words * W < size then
        insertLiteralWord L d (if v then tailMask W size else 0#W)
      else d⟩

/-- `not` -/
def Marker.not (m : Marker W) : Marker W :=
  ⟨if m.run > 0 then !m.bit else m.bit, m.run, m.lits.map (~~~ ·)⟩

def not (L : Limits W) (b : Bitmap W) : Bitmap W :=
  let c : Buf W := ⟨b.buf.prev.map Marker.not, b.buf.cur.not⟩
  ⟨b.size,
    if b.size % W = 0 then c
    else if c.cur.lits ≠ [] then c.mapLast (· &&& tailMask W b.size)
    else lastEmptyWordToLiteral L c (tailMask W b.size)⟩

/-! ### Setting one bit -/

/-- The word with only bit `i % W` set. -/
def bitWord (W i : Nat) : BitVec W := 1#W <<< (i % W)

/-- `extendAndSet(i)`, for `i ≥ size` -/
def extendAndSet (L : Limits W) (b : Bitmap W) (i : Nat) : Bitmap W :=
  let dist := totalWords W (i + 1) - totalWords W b.size
  ⟨i + 1,
    if dist > 0 then
      let c := if b.buf.cur.lits.getLast? = some 0#W then packLastLiteralWord L b.buf else b.buf
      insertLiteralWord L (addStreamOfEmptyWords L c false (dist - 1)) (bitWord W i)
    else
      let c := if b.buf.cur.lits = [] then lastEmptyWordToLiteral L b.buf (tailMask W b.size) else b.buf
      let c := c.mapLast (· ||| bitWord W i)
      if c.cur.lits.getLast? = some (BitVec.allOnes W) then packLastLiteralWord L c else c⟩

/-- Append markers as they are. -/
def Buf.pushAll (b : Buf W) (ms : List (Marker W)) : Buf W := ms.foldl Buf.push b

/-- `splitRun`, on the marker `m` that follows `ps`. `none` stands for `false`. -/
def splitRun (L : Limits W) (ps : List (Marker W)) (m : Marker W) (k : Nat) (w : BitVec W) :
    Option (Buf W) :=
  let after := m.run - k - 1
  if m.run = L.maxRun ∨ m.lits.length = L.maxLit then none
  else match k, ps with
    | 0, p :: ps =>
      if p.lits.length + 1 + (if after = 0 then m.lits.length else 0) > L.maxLit then none
      else if after = 0 then some ⟨ps, { p with lits := p.lits ++ w :: m.lits }⟩
      else some ⟨{ p with lits := p.lits ++ [w] } :: ps, ⟨m.bit, after, m.lits⟩⟩
    | k, ps =>
      if after = 0 then some ⟨ps, ⟨m.bit && decide (k > 0), k, w :: m.lits⟩⟩
      else some ⟨⟨m.bit && decide (k > 0), k, [w]⟩ :: ps, ⟨m.bit, after, m.lits⟩⟩

/-- `literalToRun`, on the marker `m` that follows `ps` and precedes `post`.
Also returns the markers that are left alone. -/
def literalToRun (L : Limits W) (ps : List (Marker W)) (m : Marker W) (post : List (Marker W))
    (j : Nat) (v : Bool) : Option (Buf W × List (Marker W)) :=
  let after := m.lits.length - j - 1
  let joinsRun : Bool := j = 0 ∧ (m.run = 0 ∨ m.bit = v)
  let left := if joinsRun then m.run else 0
  if m.lits.length = L.maxLit then none
  else
    let plain := if left ≥ L.maxRun then none
      else if joinsRun then some (⟨ps, ⟨v, m.run + 1, m.lits.drop 1⟩⟩, post)
      else some (⟨⟨m.bit, m.run, m.lits.take j⟩ :: ps, ⟨v, 1, m.lits.drop (j + 1)⟩⟩, post)
    match post with
    | n :: post =>
      if after = 0 ∧ n.bit = v then
        if left + n.run ≥ L.maxRun then none
        else if joinsRun then some (⟨ps, ⟨v, m.run + 1 + n.run, n.lits⟩⟩, post)
        else some (⟨⟨m.bit, m.run, m.lits.take j⟩ :: ps, ⟨n.bit, n.run + 1, n.lits⟩⟩, post)
      else plain
    | [] => plain

/-- `addMarker` -/
def addMarker (L : Limits W) (b : Buf W) (m : Marker W) : Buf W :=
  addStreamOfLiteralWords L (addStreamOfEmptyWords L b m.bit m.run) m.lits

/-- `canExtendWith` -/
def canExtendWith (L : Limits W) (b : Buf W) (m : Marker W) : Bool :=
  if m.run = 0 then b.cur.lits.length < L.maxLit
  else b.cur.lits = [] ∧ b.cur.bit = m.bit ∧ b.cur.run < L.maxRun

/-- The `while` loop of `replaceWord`. -/
def absorb (L : Limits W) : Buf W → List (Marker W) → Buf W × List (Marker W)
  | b, [] => (b, [])
  | b, m :: ms => if canExtendWith L b m then absorb L (addMarker L b m) ms else (b, m :: ms)

/-- `replaceWord`: rebuild the affected markers in a separate buffer, `packed`, and put them
between the markers before them and the markers after them. -/
def replaceWord (L : Limits W) (ps : List (Marker W)) (m : Marker W) (post : List (Marker W))
    (k : Nat) (w : BitVec W) : Buf W × List (Marker W) :=
  let (before, start) : List (Marker W) × Buf W := match k, ps with
    | 0, p :: ps => (ps, addMarker L emptyBuf p)
    | _, ps => (ps, emptyBuf)
  let packed :=
    if k < m.run then
      addStreamOfLiteralWords L (addStreamOfEmptyWords L
        (addWord L (addStreamOfEmptyWords L start m.bit k) w) m.bit (m.run - k - 1)) m.lits
    else
      let j := k - m.run
      addStreamOfLiteralWords L (addWord L (addStreamOfLiteralWords L
        (addStreamOfEmptyWords L start m.bit m.run) (m.lits.take j)) w) (m.lits.drop (j + 1))
  let (packed, rest) := absorb L packed post
  (⟨packed.prev ++ before, packed.cur⟩, rest)

/-- The new value of a word when setting bit `i % W` to `v`. -/
def updateWord (w : BitVec W) (i : Nat) (v : Bool) : BitVec W :=
  if v then w ||| bitWord W i else w &&& ~~~ bitWord W i

/-- `setInMarker`; `partialWord` tells whether the bit is in a last, partial word. -/
def setInMarker (L : Limits W) (ps : List (Marker W)) (m : Marker W) (post : List (Marker W))
    (k i : Nat) (v partialWord : Bool) : Buf W × List (Marker W) :=
  if k < m.run then
    if m.bit ≠ v then
      let w := if v then bitWord W i else ~~~ bitWord W i
      match splitRun L ps m k w with
      | some b => (b, post)
      | none => replaceWord L ps m post k w
    else (⟨ps, m⟩, post)
  else
    let j := k - m.run
    let old := m.lits.getD j 0#W
    let w := updateWord old i v
    if clean w = false ∨ w = old ∨ partialWord then (⟨ps, { m with lits := m.lits.set j w }⟩, post)
    else match literalToRun L ps m post j v with
      | some r => r
      | none => replaceWord L ps m post k w

/-- `locateAndSet`: `ps` are the markers already skipped, most recent first. -/
def locateAndSet (L : Limits W) (i : Nat) (v partialWord : Bool) :
    List (Marker W) → Marker W → List (Marker W) → Nat → Buf W
  | ps, m, post, k =>
    if k < m.run + m.lits.length then
      let (b, rest) := setInMarker L ps m post k i v partialWord
      b.pushAll rest
    else match post with
      | [] => ⟨ps, m⟩
      | n :: post => locateAndSet L i v partialWord (m :: ps) n post (k - (m.run + m.lits.length))

/-- `set(i)` and `clear(i)` -/
def set (L : Limits W) (b : Bitmap W) (i : Nat) (v : Bool) : Bitmap W :=
  if i < b.size then
    match b.buf.prev.reverse ++ [b.buf.cur] with
    | [] => b
    | m :: post => ⟨b.size, locateAndSet L i v (i / W = b.size / W) [] m post (i / W)⟩
  else if v then extendAndSet L b i
  else setSizeInBits L b (i + 1) false

end Ewah
