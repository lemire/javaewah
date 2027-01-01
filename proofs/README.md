# The EWAH encoding is canonical: a Lean proof

These files prove, in [Lean 4](https://lean-lang.org), that a bitset of a given
size has exactly one packed EWAH encoding, and that our operations preserve it.

    cd proofs
    lake build --wfail

There are no dependencies besides Lean. The build fails if a proof does not check;
`--wfail` also rejects unfinished proofs (`sorry`), which are only warnings otherwise.

`EwahProof/Model.lean` transcribes the Java methods that write to the buffer. It is
generic in the word width and in the marker capacities, so the results hold for the
64-bit and 32-bit classes. A bitmap is *canonical* when it has as few markers as
possible, complete words are literals exactly when they are neither 0 nor ~0, and a
last partial word is a literal with its unused bits set to zero.

| Theorem | Statement |
|---|---|
| `canonical_unique` | Two canonical bitmaps with the same `sizeInBits` and the same bits have identical buffers and `rlw.position`. |
| `empty_canonical` | A new bitmap is canonical. |
| `set_canonical` | `set(i)` and `clear(i)` keep a bitmap canonical. |
| `setInPlace_canonical`, `extendAndSet_canonical` | They change bit `i` and no other, within the bitmap and past its end. |
| `setSizeInBits_canonical` | `setSizeInBits` keeps a bitmap canonical and appends the expected bits. `compose` only uses this method. |
| `setSizeInBitsWithinLastWord_canonical` | Same for `setSizeInBitsWithinLastWord`. |
| `not_canonical` | `not` keeps a bitmap canonical and negates every bit. |
| `streamed_canonical`, `streamed_whole` | Results written with `addWord`, `addStreamOfEmptyWords` and `writeLiteralWords` are canonical: `and`, `or`, `xor`, `andNot`, `shift`, `threshold` and the aggregations. |
| `canonical_block`, `canonical_inner_block` | In a canonical bitmap, only the last literal word may be 0 or ~0. This is why `writeLiteralWords` can copy blocks in bulk, and only checks those at the end of the buffer. |

## What is not proved

- The proof is about the model, not the Java source: if the Java code changes,
  the model must be updated by hand.
- The main loops of `and`, `or`, `xor`, `andNot`, `shift`, `threshold` and the
  aggregations are not modeled. Their results are canonical whatever words they
  compute, provided that the number of words matches the size. That the words are
  the right ones is left to the Java tests.
- The size matters: {0} with `sizeInBits` 1 and {0} with `sizeInBits` 100 are equal
  according to `equals`, but have different encodings.
- The operations preserve the canonical form: they do not repair a bitmap that was not
  canonical, such as one written by an older version, or built by hand with
  `addLiteralWord`. Such bitmaps still work with `equals` and `hashCode`.
- Integer overflow is not modeled.
