RSpec.describe Substitutes::TieredMatcher do
  subject(:result) { described_class.call(grid) }

  context 'when grid is empty' do
    let(:grid) { [] }

    it { is_expected.to eq([[], 0.0]) }
  end

  context 'when all cells are incompatible' do
    let(:grid) { [%w[X X], %w[X X]] }

    it { is_expected.to eq([[], 0.0]) }
  end

  context 'with tier 0 (no malus)' do
    context 'with a simple match' do
      let(:grid) { [[0]] }

      it { is_expected.to eq([[[0, 0, 0.0]], 0.0]) }
    end

    context 'when augmenting path is needed' do
      # mp1 (DM/CM) can sub with bp1 (CM) or bp2 (DM) — both malus 0
      # mp2 (CM) can only sub with bp1 (CM) — malus 0, or bp2 (DM) — malus 1.5
      # Greedy would assign mp1→bp1 and leave mp2 with malus 1.5
      # TieredMatcher reassigns mp1→bp2 (still 0) to free bp1 for mp2
      let(:grid) { [[0, 0], [0, 1.5]] }

      it 'assigns zero total malus' do
        _, total = result
        expect(total).to eq(0.0)
      end

      it 'matches each player to a unique bench player' do
        assignments, = result
        expect(assignments).to contain_exactly([0, 1, 0.0], [1, 0, 0.0])
      end
    end

    context 'when only one bench player is available for two main players' do
      let(:grid) { [[0], [0]] }

      it 'matches only one player' do
        assignments, = result
        expect(assignments.size).to eq(1)
      end

      it 'assigns zero total malus' do
        _, total = result
        expect(total).to eq(0.0)
      end
    end
  end

  context 'with tier 1.5' do
    context 'when no tier 0 option exists' do
      let(:grid) { [[1.5]] }

      it { is_expected.to eq([[[0, 0, 1.5]], 1.5]) }
    end

    context 'when augmenting path is needed within tier 1.5' do
      let(:grid) { [[1.5, 1.5], [1.5, 3.0]] }

      it 'assigns 1.5 malus to both players' do
        assignments, = result
        expect(assignments.map { |_, _, v| v }).to all(eq(1.5))
      end

      it 'returns total malus of 3.0' do
        _, total = result
        expect(total).to eq(3.0)
      end
    end

    context 'when a bench player matched in tier 0 cannot be stolen by tier 1.5' do
      let(:grid) { [[0], [1.5]] }

      it 'returns the tier 0 assignment only' do
        assignments, = result
        expect(assignments).to eq([[0, 0, 0.0]])
      end

      it 'returns zero total malus' do
        _, total = result
        expect(total).to eq(0.0)
      end
    end
  end

  context 'with tier 3.0' do
    context 'when no tier 0 or 1.5 option exists' do
      let(:grid) { [[3.0]] }

      it { is_expected.to eq([[[0, 0, 3.0]], 3.0]) }
    end

    context 'when a bench player matched in tier 0 cannot be stolen by tier 3.0' do
      let(:grid) { [[0], [3.0]] }

      it 'returns the tier 0 assignment only' do
        assignments, = result
        expect(assignments).to eq([[0, 0, 0.0]])
      end

      it 'returns zero total malus' do
        _, total = result
        expect(total).to eq(0.0)
      end
    end
  end

  context 'when a tier-0 matched column can be freed by escaping to another tier-0 column' do
    # Module 4-4-1-1 real case:
    #              col0(Dc/Dd)  col1(Dc)  col2(W/A)
    # row0(Dc):         0          0         X      — two native options
    # row1(E):         3.0         X        3.0     — no native option, all M_MALUS
    # row2(E/W):       3.0         X         0      — W is native
    #
    # Tier-0 matches row0→col0, row2→col2 and locks them.
    # row1(E) is left unmatched because both its options (col0, col2) are locked.
    # row0(Dc) can escape to col1 (also 0 malus), freeing col0 for row1(E).
    let(:grid) do
      [
        [0, 0, 'X'],
        [3.0, 'X', 3.0],
        [3.0, 'X', 0]
      ]
    end

    it 'matches all three rows' do
      assignments, = result
      expect(assignments.size).to eq(3)
    end

    it 'assigns the E row via freed column' do
      assignments, = result
      expect(assignments).to include([1, 0, 3.0])
    end

    it 'returns total malus of 3.0' do
      _, total = result
      expect(total).to eq(3.0)
    end
  end

  context 'when two rows share the only tier-0 column and one can escape to tier 1.5' do
    # Module 4-4-1-1 real case:
    #            Timber(C)  Enciso(T,A)  Gboho(W)
    # Bouaddi(C):    0         3.0          X     — Timber is native
    # Gouiri(T/A):  3.0         0          1.5    — Enciso is native (T∩[T,A]), Gboho has S_MALUS
    # Ramos(A/Pc):   X          0          3.0    — Enciso is native (A∩[T,A])
    #
    # Greedy tier-0 assigns Gouiri→Enciso, leaving Ramos with Gboho (3.0). Total = 3.0.
    # Correct: Gouiri escapes to Gboho (1.5), freeing Enciso for Ramos (0). Total = 1.5.
    let(:grid) do
      [
        [0, 3.0, 'X'],
        [3.0, 0, 1.5],
        ['X', 0, 3.0]
      ]
    end

    it 'assigns the third row to the shared tier-0 column' do
      assignments, = result
      expect(assignments).to include([2, 1, 0.0])
    end

    it 'returns minimum total malus of 1.5' do
      _, total = result
      expect(total).to eq(1.5)
    end
  end

  context 'with mixed tiers across different rows' do
    let(:grid) { [[0, 'X'], ['X', 3.0]] }

    it 'matches each player in their respective tier' do
      assignments, = result
      expect(assignments).to contain_exactly([0, 0, 0.0], [1, 1, 3.0])
    end

    it 'returns correct total malus' do
      _, total = result
      expect(total).to eq(3.0)
    end
  end

  context 'when a non-native row steals the only slot from a native row' do
    # Dd (row0) can sub Dc(bench) only with 1.5 malus, M(bench) is incompatible
    # Dc (row1) can sub Dc(bench) natively (0 malus)
    # Current greedy: Dd→Dc(bench)(1.5), Dc unmatched  ← WRONG
    # Expected: Dc→Dc(bench)(0), Dd unmatched            ← 1 zero-malus sub wins
    let(:grid) do
      [
        [1.5, 'X'], # Dd: Dc(bench)=1.5, M(bench)=X
        [0, 'X'] # Dc: Dc(bench)=0,   M(bench)=X
      ]
    end

    it 'performs exactly one zero-malus substitution' do
      assignments, = result
      expect(assignments).to eq([[1, 0, 0.0]])
    end

    it 'returns zero total malus' do
      _, total = result
      expect(total).to eq(0.0)
    end
  end

  context 'when a non-native row steals a slot but another slot is available for it' do
    # Dd (row0): Dc(bench)=1.5, M(bench)=3.0
    # Dc (row1): Dc(bench)=0,   M(bench)=X
    # Expected: Dc→Dc(bench)(0) [zero-malus first], Dd→M(bench)(3.0) [remaining slot]
    let(:grid) do
      [
        [1.5, 3.0], # Dd: both bench players substitutable with malus
        [0, 'X'] # Dc: only Dc(bench) natively
      ]
    end

    it 'performs both substitutions' do
      assignments, = result
      expect(assignments.size).to eq(2)
    end

    it 'assigns Dc to the zero-malus slot' do
      assignments, = result
      expect(assignments).to include([1, 0, 0.0])
    end

    it 'assigns Dd to the remaining slot with malus' do
      assignments, = result
      expect(assignments).to include([0, 1, 3.0])
    end

    it 'returns total malus of 3.0' do
      _, total = result
      expect(total).to eq(3.0)
    end
  end

  context 'when squeeze reassigns tier-1.5 rows to earlier bench positions' do
    # Two identical rows can use bench1 or bench3 (both 1.5).
    # A zero-tier row holds bench1 in phase 1 but escapes to bench2 via phase 2b,
    # which lets row1 grab bench1 through augmentation — leaving row0 at bench3.
    # Squeeze then restores priority: row0 (lower idx) gets bench1, row1 gets bench3.
    #
    #              bench0  bench1  bench2  bench3
    # row0 (Dd):    X      1.5      X      1.5
    # row1 (Dd):    X      1.5      X      1.5
    # row2 (Dc):    X       0       0       X
    let(:grid) do
      [
        ['X', 1.5, 'X', 1.5],
        ['X', 1.5, 'X', 1.5],
        ['X', 0, 0, 'X']
      ]
    end

    it 'matches all three rows' do
      assignments, = result
      expect(assignments.size).to eq(3)
    end

    it 'assigns row0 to the earlier bench position (bench1) after squeeze' do
      assignments, = result
      expect(assignments).to include([0, 1, 1.5])
    end

    it 'assigns row1 to the later bench position (bench3) after squeeze' do
      assignments, = result
      expect(assignments).to include([1, 3, 1.5])
    end

    it 'preserves the zero-malus assignment for the zero-tier row' do
      assignments, = result
      expect(assignments).to include([2, 2, 0.0])
    end

    it 'returns total malus of 3.0' do
      _, total = result
      expect(total).to eq(3.0)
    end
  end

  context 'when one tier-1.5 row has only one bench option and squeeze preserves it' do
    # row0 can use bench1 or bench3 (both 1.5); row1 can only use bench1.
    # A zero-tier row holds bench1 in phase 1, escapes to bench2 in phase 2b,
    # letting row1 claim bench1 — leaving row0 at bench3.
    # Squeeze tries to move row0 to bench1 (greedy, lower idx) but augment_tier
    # displaces row0 back to bench3 because row1 has no other option.
    #
    #              bench0  bench1  bench2  bench3
    # row0 (Dd):    X      1.5      X      1.5
    # row1 (Dc):    X      1.5      X       X
    # row2 (Dc):    X       0       0       X
    let(:grid) do
      [
        ['X', 1.5, 'X', 1.5],
        ['X', 1.5, 'X', 'X'],
        ['X', 0, 0, 'X']
      ]
    end

    it 'matches all three rows' do
      assignments, = result
      expect(assignments.size).to eq(3)
    end

    it 'keeps row1 at its only bench option (bench1)' do
      assignments, = result
      expect(assignments).to include([1, 1, 1.5])
    end

    it 'assigns row0 to the remaining bench option (bench3)' do
      assignments, = result
      expect(assignments).to include([0, 3, 1.5])
    end

    it 'preserves the zero-malus assignment for the zero-tier row' do
      assignments, = result
      expect(assignments).to include([2, 2, 0.0])
    end

    it 'returns total malus of 3.0' do
      _, total = result
      expect(total).to eq(3.0)
    end
  end

  context 'when E/W, T/A, A/Pc compete for A, C, W/A bench players' do
    # Module 4-4-1-1 real case:
    #              col0(A)  col1(C)  col2(W/A)
    # row0(E/W):    3.0      1.5       0       — W is native (col2), C has S_MALUS
    # row1(T/A):     0       3.0       0       — A and W/A are native
    # row2(A/Pc):    0        X        0       — A and W/A are native, C incompatible
    #
    # Tier-0 greedy takes E/W→col2, T/A→col0. A/Pc displaces T/A to col1 (M_MALUS).
    # 2-opt improvement swaps E/W↔T/A: E/W→col1 (S_MALUS), T/A→col2 (native). Total = 1.5.
    let(:grid) do
      [
        [3.0, 1.5, 0],
        [0, 3.0, 0],
        [0, 'X', 0]
      ]
    end

    it 'matches all three rows' do
      assignments, = result
      expect(assignments.size).to eq(3)
    end

    it 'assigns E/W to the C bench player after 2-opt improvement' do
      assignments, = result
      expect(assignments).to include([0, 1, 1.5])
    end

    it 'returns minimum total malus of 1.5' do
      _, total = result
      expect(total).to eq(1.5)
    end
  end

  context 'when Dd, Dc, Dc did not play, bench has Por, Pc, T, M, Dc, Dc' do
    # Main players absent: Dd (row0), Dc (row1), Dc (row2)
    # Bench players:        Por(col0), Pc(col1), T(col2), M(col3), Dc(col4), Dc(col5)
    #
    #             Por  Pc   T   M    Dc   Dc
    # Dd (row0):   X    X   X   X   1.5  1.5
    # Dc (row1):   X    X   X  3.0   0    0
    # Dc (row2):   X    X   X  3.0   0    0
    #
    # Dd can only sub with Dc bench (1.5 malus each), no zero-malus option.
    # Both Dc players have two native zero-malus slots (Dc bench).
    # If Dd steals a Dc slot (1.5), one Dc is forced to M bench (3.0) — 1 zero-malus sub.
    # Correct: both Dc players take native Dc slots (0 each), Dd unmatched — 2 zero-malus subs.
    let(:grid) do
      [
        ['X', 'X', 'X', 'X', 1.5, 1.5], # Dd
        ['X', 'X', 'X', 3.0, 0, 0], # Dc
        ['X', 'X', 'X', 3.0, 0, 0] # Dc
      ]
    end

    it 'matches both Dc players, leaves Dd unmatched' do
      assignments, = result
      expect(assignments.size).to eq(2)
    end

    it 'assigns both Dc players to native Dc bench slots (zero-malus)' do
      assignments, = result
      expect(assignments.map { |_, _, v| v }).to all(eq(0.0))
    end

    it 'returns zero total malus' do
      _, total = result
      expect(total).to eq(0.0)
    end
  end

  context 'when Dd, C, E/W did not play, bench has Dc, Dc, Ds/Dd/E, Ds/Dd/E, M, E, W/A' do
    # Main players absent: Dd (row0), C (row1), E/W (row2)
    # Bench players: Dc(col0), Dc(col1), Ds/Dd/E(col2), Ds/Dd/E(col3), M(col4), E(col5), W/A(col6)
    #
    #              Dc   Dc  Ds/Dd/E Ds/Dd/E   M    E   W/A
    # Dd  (row0): 1.5  1.5    0       0       X   3.0   X
    # C   (row1):  X    X    1.5     1.5     1.5  1.5   X
    # E/W (row2):  X    X     0       0      1.5   0    0
    #
    # Dd and E/W both have zero-malus options on Ds/Dd/E bench players (col2, col3).
    # C has no zero-malus option — all available bench players cost S_MALUS (1.5).
    # Optimal: Dd and E/W take the two native Ds/Dd/E slots (0 each),
    #          C takes any remaining compatible slot (M, E — all 1.5). Total: 1.5.
    let(:grid) do
      [
        [1.5, 1.5, 0, 0, 'X', 3.0, 'X'], # Dd
        ['X', 'X', 1.5, 1.5, 1.5, 1.5, 'X'], # C
        ['X', 'X', 0, 0, 1.5, 0, 0] # E/W
      ]
    end

    it 'matches all three players' do
      assignments, = result
      expect(assignments.size).to eq(3)
    end

    it 'assigns Dd and E/W to zero-malus slots' do
      assignments, = result
      zero_malus = assignments.select { |_, _, v| v.zero? }
      expect(zero_malus.size).to eq(2)
    end

    it 'assigns C with 1.5 malus' do
      assignments, = result
      expect(assignments).to include([1, be_a(Integer), 1.5])
    end

    it 'returns total malus of 1.5' do
      _, total = result
      expect(total).to eq(1.5)
    end
  end

  context 'when Dc and E did not play, bench has W/A, Dc/E, W/A, C, Dd/E, Ds/E, Dc/Ds' do
    # Main players absent: Dc (row0), E (row1)
    # Bench players: W/A(col0), Dc/E(col1), W/A(col2), C(col3), Dd/E(col4), Ds/E(col5), Dc/Ds(col6)
    #
    #              W/A  Dc/E  W/A   C   Dd/E  Ds/E  Dc/Ds
    # Dc  (row0):   X    0    X     X   1.5   1.5    0
    # E   (row1):  1.5   0   1.5   1.5   0     0    3.0
    #
    # Both Dc and E have a zero-malus option on col1 (Dc/E).
    # Dc also has col6 (Dc/Ds) at zero; E also has col4 (Dd/E) and col5 (Ds/E) at zero.
    # Greedy assigns Dc→col1 (earliest zero for Dc), then E→col4 (earliest remaining zero for E).
    # Both substitutions are zero-malus, total = 0.
    let(:grid) do
      [
        ['X', 0, 'X', 'X', 1.5, 1.5, 0], # Dc
        [1.5, 0, 1.5, 1.5, 0, 0, 3.0] # E
      ]
    end

    it 'matches both players' do
      assignments, = result
      expect(assignments.size).to eq(2)
    end

    it 'assigns Dc to Dc/E bench (col1, zero-malus)' do
      assignments, = result
      expect(assignments).to include([0, 1, 0.0])
    end

    it 'assigns E to Dd/E bench (col4, zero-malus)' do
      assignments, = result
      expect(assignments).to include([1, 4, 0.0])
    end

    it 'returns zero total malus' do
      _, total = result
      expect(total).to eq(0.0)
    end
  end

  context 'when M and C did not play, bench has T and M/C' do
    # M  (row0): T(bench)=X (T cannot cover M), M/C(bench)=0 (native)
    # C  (row1): T(bench)=3.0 (M_MALUS),        M/C(bench)=0 (native)
    # Both compete for the single zero-malus slot (M/C bench).
    # M has no alternative: if M/C goes to C, M is unmatched → only 1 sub total.
    # Correct: M→M/C(0) [native, frees T for C], C→T(3.0) → 2 subs, 1 zero-malus.
    let(:grid) do
      [
        ['X', 0], # M: T(bench)=X, M/C(bench)=0
        [3.0, 0] # C: T(bench)=3.0, M/C(bench)=0
      ]
    end

    it 'matches both players' do
      assignments, = result
      expect(assignments.size).to eq(2)
    end

    it 'assigns M natively to M/C bench (zero-malus)' do
      assignments, = result
      expect(assignments).to include([0, 1, 0.0])
    end

    it 'assigns C to T bench with 3.0 malus' do
      assignments, = result
      expect(assignments).to include([1, 0, 3.0])
    end

    it 'returns total malus of 3.0' do
      _, total = result
      expect(total).to eq(3.0)
    end
  end

  context 'when E/W and A/Pc did not play, bench has W/A, T/A, W, M, C, W' do
    # Main players absent: E/W (row0), A/Pc (row1)
    # Bench players: W/A(col0), T/A(col1), W(col2), M(col3), C(col4), W(col5)
    #
    #              W/A   T/A    W    M    C    W
    # E/W  (row0):  0    1.5    0   1.5  1.5   0   — W native; T→W=1.5, E→M/C=1.5
    # A/Pc (row1):  0     0    3.0   X    X   3.0  — A native in W/A and T/A; M,C incompatible
    #
    # Phase 1: E/W→col0(0), A/Pc displaces E/W via augment → E/W→col2, A/Pc→col0.
    # Squeeze: reassigns both to lowest-indexed bench slots → E/W→col0(W/A), A/Pc→col1(T/A).
    # Both substitutions are zero-malus. Total: 0.
    let(:grid) do
      [
        [0, 1.5, 0, 1.5, 1.5, 0],
        [0, 0, 3.0, 'X', 'X', 3.0]
      ]
    end

    it 'matches both players' do
      assignments, = result
      expect(assignments.size).to eq(2)
    end

    it 'assigns E/W to W/A bench (col0, zero-malus) after squeeze' do
      assignments, = result
      expect(assignments).to include([0, 0, 0.0])
    end

    it 'assigns A/Pc to T/A bench (col1, zero-malus) after squeeze' do
      assignments, = result
      expect(assignments).to include([1, 1, 0.0])
    end

    it 'returns zero total malus' do
      _, total = result
      expect(total).to eq(0.0)
    end
  end

  context 'when Dd, Dc, E did not play, bench has E, Dc/E, T, T/W' do
    # Dd can only reach col0(3.0) and col1(1.5), but both are taken by Dc and E
    # with zero-malus matches that have no alternative zero-malus escape.
    # The algorithm must leave Dd unmatched rather than sacrifice zero-malus count.
    # col0=E, col1=Dc/E, col2=T, col3=T/W
    let(:grid) do
      [
        [3.0, 1.5, 'X', 'X'], # Dd: can only use E(3.0) or Dc/E(1.5)
        ['X', 0, 'X', 'X'], # Dc: only Dc/E(0)
        [0, 0, 'X', 3.0] # E:  E(0), Dc/E(0), or T/W(3.0)
      ]
    end

    it 'matches Dc to Dc/E bench with zero malus' do
      assignments, = result
      expect(assignments).to include([1, 1, 0.0])
    end

    it 'matches E to E bench with zero malus' do
      assignments, = result
      expect(assignments).to include([2, 0, 0.0])
    end

    it 'leaves Dd unmatched' do
      assignments, = result
      expect(assignments.map(&:first)).not_to include(0)
    end

    it 'returns total malus of 0.0' do
      _, total = result
      expect(total).to eq(0.0)
    end
  end

  context 'when Dd and Dc did not play, bench has E/W, Dc/Dd, M' do
    # Main players absent: Dd (row0), Dc (row1)
    # Bench players: E/W(col0), Dc/Dd(col1), M(col2)
    #
    #             E/W  Dc/Dd   M
    # Dd (row0): 3.0    0      X   — Dc/Dd native; E/W with M_MALUS; M incompatible
    # Dc (row1):  X     0     3.0  — Dc/Dd native; E/W incompatible; M with M_MALUS
    #
    # Phase 1: Dd→col1(0), Dc unmatched. Phase 2a: Dc→col2(3.0).
    # Improve: Dd holds col1(0); Dc would benefit (0 < 3.0). Dd has no zero-malus escape,
    # but can escape to E/W(col0, 3.0) — escape_val(3.0) == val_j(3.0), col0 < col_j(col2).
    # Neutral malus swap that uses an earlier bench position.
    # Result: Dc→Dc/Dd(col1, 0), Dd→E/W(col0, 3.0). Total: 3.0.
    let(:grid) do
      [
        [3.0, 0, 'X'], # Dd: E/W=M_MALUS, Dc/Dd=native, M=incompatible
        ['X', 0, 3.0] # Dc: E/W=incompatible, Dc/Dd=native, M=M_MALUS
      ]
    end

    it 'matches both players' do
      assignments, = result
      expect(assignments.size).to eq(2)
    end

    it 'assigns Dc to the Dc/Dd bench slot (zero-malus)' do
      assignments, = result
      expect(assignments).to include([1, 1, 0.0])
    end

    it 'assigns Dd to the E/W bench slot (3.0 malus)' do
      assignments, = result
      expect(assignments).to include([0, 0, 3.0])
    end

    it 'returns total malus of 3.0' do
      _, total = result
      expect(total).to eq(3.0)
    end
  end

  context 'when C/T, E/W, T did not play, bench has Pc, W/A, M, Dd/E, Ds/E' do
    # Main players absent: C/T (row0), E/W (row1), T (row2)
    # Bench players: Pc(col0), W/A(col1), M(col2), Dd/E(col3), Ds/E(col4)
    #
    #              Pc   W/A   M   Dd/E  Ds/E
    # C/T (row0): 3.0   1.5  1.5  1.5   1.5  — no native; T→W=1.5, C→M/E=1.5
    # E/W (row1): 3.0    0   1.5   0     0   — W native (W/A), E native (Dd/E, Ds/E)
    # T   (row2): 3.0   1.5   X    X     X   — no native; T→W=1.5; M/Dd/Ds incompatible
    #
    # Phase 1: E/W→W/A (col1, zero-malus). C/T and T have no zero-malus options.
    # Phase 2a: C/T→M (col2, 1.5). T→Pc (col0, 3.0).
    # Improve (try_escape_swap): E/W escapes col1→col3 (still 0), freeing col1 for T (1.5).
    # Result: C/T→M (1.5), E/W→Dd/E (0), T→W/A (1.5). Total: 3.0.
    let(:grid) do
      [
        [3.0, 1.5, 1.5, 1.5, 1.5], # C/T
        [3.0, 0, 1.5, 0, 0], # E/W
        [3.0, 1.5, 'X', 'X', 'X'] # T
      ]
    end

    it 'matches all three players' do
      assignments, = result
      expect(assignments.size).to eq(3)
    end

    it 'assigns E/W to a zero-malus bench slot after escape' do
      assignments, = result
      zero_assignments = assignments.select { |r, _, v| r == 1 && v.zero? }
      expect(zero_assignments.size).to eq(1)
    end

    it 'assigns T to W/A bench (col1, 1.5 malus) after E/W escapes' do
      assignments, = result
      expect(assignments).to include([2, 1, 1.5])
    end

    it 'assigns C/T with 1.5 malus' do
      assignments, = result
      expect(assignments).to include([0, be_a(Integer), 1.5])
    end

    it 'returns total malus of 3.0' do
      _, total = result
      expect(total).to eq(3.0)
    end
  end

  context 'when Dc, Dc, E did not play, bench has Dd/E, T/W, M, T/W, C, Pc' do
    # Main players absent: Dc (row0), Dc (row1), E (row2)
    # Bench players: Dd/E(col0), T/W(col1), M(col2), T/W(col3), C(col4), Pc(col5)
    #
    #              Dd/E  T/W   M   T/W   C   Pc
    # Dc  (row0):  1.5    X   3.0   X    X    X
    # Dc  (row1):  1.5    X   3.0   X    X    X
    # E   (row2):   0    3.0  1.5  3.0  1.5   X
    #
    # E has a zero-malus match on Dd/E (E part native). Both Dc players can reach
    # Dd/E (1.5) and M (3.0). Only one Dc can use M (col2); the other is unmatched.
    # try_escape_swap must NOT move E from Dd/E to T/W (0→3.0) just to give Dc a
    # cheaper Dd/E slot (3.0→1.5): net malus change = +3.0 - 1.5 = +1.5 (worse).
    # Correct: E→Dd/E(0), Dc→M(3.0), second Dc unmatched. Total: 3.0.
    let(:grid) do
      [
        [1.5, 'X', 3.0, 'X', 'X', 'X'], # Dc
        [1.5, 'X', 3.0, 'X', 'X', 'X'], # Dc
        [0, 3.0, 1.5, 3.0, 1.5, 'X'] # E
      ]
    end

    it 'matches E and one Dc, leaves second Dc unmatched' do
      assignments, = result
      expect(assignments.size).to eq(2)
    end

    it 'assigns E to Dd/E bench (zero-malus)' do
      assignments, = result
      expect(assignments).to include([2, 0, 0.0])
    end

    it 'assigns one Dc to M bench (3.0 malus)' do
      assignments, = result
      expect(assignments).to include([be_in([0, 1]), 2, 3.0])
    end

    it 'returns total malus of 3.0' do
      _, total = result
      expect(total).to eq(3.0)
    end
  end

  context 'when E/W and A/Pc did not play, bench has W/A, T/W, Pc, Ds/E' do
    # Main players absent: E/W (row0), A/Pc (row1)
    # Bench players: W/A(col0), T/W(col1), Pc(col2), Ds/E(col3)
    #
    #              W/A  T/W   Pc  Ds/E
    # E/W (row0):   0    0   3.0   0   — W native (W/A, T/W), E native (Ds/E)
    # A/Pc(row1):   0   3.0   0    X   — A native (W/A), Pc native
    #
    # Multiple valid zero-malus assignments exist. minimize_tier_columns picks the
    # minimum column-index sum: A/Pc escapes col0 to free it from E/W,
    # so A/Pc→col0(W/A) + E/W→col1(T/W) = sum 1 < E/W→col0 + A/Pc→col2 = sum 2.
    let(:grid) do
      [
        [0, 0, 3.0, 0], # E/W
        [0, 3.0, 0, 'X'] # A/Pc
      ]
    end

    it 'matches both players' do
      assignments, = result
      expect(assignments.size).to eq(2)
    end

    it 'assigns A/Pc to W/A bench (col0, zero-malus) after minimize' do
      assignments, = result
      expect(assignments).to include([1, 0, 0.0])
    end

    it 'assigns E/W to T/W bench (col1, zero-malus) after minimize' do
      assignments, = result
      expect(assignments).to include([0, 1, 0.0])
    end

    it 'returns zero total malus' do
      _, total = result
      expect(total).to eq(0.0)
    end
  end

  context 'when Dc, Dc, C/T, E/W, W, A/Pc did not play, bench has Por, Pc, T, W, C, M, Dd/E, Ds/E' do
    # Main players absent: Dc (row0), Dc (row1), C/T (row2), E/W (row3), W (row4), A/Pc (row5)
    # Bench players: Por(col0), Pc(col1), T(col2), W(col3), C(col4), M(col5), Dd/E(col6), Ds/E(col7)
    #
    #              Por   Pc    T    W    C    M   Dd/E  Ds/E
    # Dc  (row0):   X    X    X    X    X   3.0  1.5   1.5
    # Dc  (row1):   X    X    X    X    X   3.0  1.5   1.5
    # C/T (row2):   X   3.0   0   1.5   0   1.5  1.5   1.5
    # E/W (row3):   X   3.0  1.5   0   1.5  1.5   0     0
    # W   (row4):   X   3.0  1.5   0    X    X   3.0   3.0
    # A/Pc(row5):   X    0   3.0  3.0   X    X    X     X
    #
    # Phase 1: A/Pc→Pc(0), C/T→T(0), E/W→Dd/E(0), W→W(0).
    # Phase 2a: Dc(idx0)→Ds/E(1.5), Dc(idx1)→M(3.0).
    # Improve: try_escape_swap for E/W finds no free zero-malus escape col (col3/col7 taken),
    #   non-zero fallback (C, 1.5) is rejected because it would move E/W off its zero slot.
    # Squeeze tier-0: E/W displaced to col6(Dd/E), W gets col3(W). Both stay at 0.
    # Result: Dc→Ds/E(1.5), Dc→M(3.0), C/T→T(0), E/W→Dd/E(0), W→W(0), A/Pc→Pc(0). Total: 4.5.
    let(:grid) do
      [
        ['X', 'X', 'X', 'X', 'X', 3.0, 1.5, 1.5], # Dc
        ['X', 'X', 'X', 'X', 'X', 3.0, 1.5, 1.5], # Dc
        ['X', 3.0, 0, 1.5, 0, 1.5, 1.5, 1.5], # C/T
        ['X', 3.0, 1.5, 0, 1.5, 1.5, 0, 0], # E/W
        ['X', 3.0, 1.5, 0, 'X', 'X', 3.0, 3.0], # W
        ['X', 0, 3.0, 3.0, 'X', 'X', 'X', 'X'] # A/Pc
      ]
    end

    it 'matches all six players' do
      assignments, = result
      expect(assignments.size).to eq(6)
    end

    it 'assigns C/T to T bench (col2, zero-malus)' do
      assignments, = result
      expect(assignments).to include([2, 2, 0.0])
    end

    it 'assigns W to W bench (col3, zero-malus)' do
      assignments, = result
      expect(assignments).to include([4, 3, 0.0])
    end

    it 'assigns A/Pc to Pc bench (col1, zero-malus)' do
      assignments, = result
      expect(assignments).to include([5, 1, 0.0])
    end

    it 'assigns E/W to a zero-malus E bench slot' do
      assignments, = result
      ew = assignments.find { |r, _c, _v| r == 3 }
      expect(ew[2]).to eq(0.0)
    end

    it 'assigns E/W to Dd/E or Ds/E bench col' do
      assignments, = result
      ew = assignments.find { |r, _c, _v| r == 3 }
      expect(ew[1]).to be_in([6, 7])
    end

    it 'assigns one Dc to Ds/E bench (1.5 malus)' do
      assignments, = result
      expect(assignments).to include([be_in([0, 1]), 7, 1.5])
    end

    it 'assigns one Dc to M bench (3.0 malus)' do
      assignments, = result
      expect(assignments).to include([be_in([0, 1]), 5, 3.0])
    end

    it 'returns total malus of 4.5' do
      _, total = result
      expect(total).to eq(4.5)
    end
  end

  context 'when Dc, Dc, E/W did not play, bench has Ds/E, W/A, Dc, Dd/E, W/A' do
    # Main players absent: Dc (row0), Dc (row1), E/W (row2)
    # Bench players: Ds/E(col0), W/A(col1), Dc(col2), Dd/E(col3), W/A(col4)
    #
    #              Ds/E  W/A  Dc   Dd/E  W/A
    # Dc  (row0): 1.5    X    0    1.5   X
    # Dc  (row1): 1.5    X    0    1.5   X
    # E/W (row2):  0     0    X     0    0
    #
    # Only one Dc bench slot (col2) — only one Dc can get zero-malus.
    # E/W has four zero-malus options (col0, col1, col3, col4).
    # cross_tier_squeeze: second Dc needs col0 (Ds/E, 1.5) — earlier than col3.
    # E/W yields col0 and escapes to col1 (W/A, also zero). Total: 1.5.
    let(:grid) do
      [
        [1.5, 'X', 0, 1.5, 'X'], # Dc
        [1.5, 'X', 0, 1.5, 'X'], # Dc
        [0, 0, 'X', 0, 0] # E/W
      ]
    end

    it 'matches all three players' do
      assignments, = result
      expect(assignments.size).to eq(3)
    end

    it 'assigns two zero-malus substitutions' do
      assignments, = result
      expect(assignments.count { |_, _, v| v.zero? }).to eq(2)
    end

    it 'assigns one Dc to the Dc bench slot (col2, zero-malus)' do
      assignments, = result
      expect(assignments).to include([be_in([0, 1]), 2, 0.0])
    end

    it 'assigns the other Dc to Ds/E bench (col0, 1.5 malus) — earliest available' do
      assignments, = result
      expect(assignments).to include([be_in([0, 1]), 0, 1.5])
    end

    it 'assigns E/W to W/A bench (col1, zero-malus) after yielding col0' do
      assignments, = result
      expect(assignments).to include([2, 1, 0.0])
    end

    it 'returns total malus of 1.5' do
      _, total = result
      expect(total).to eq(1.5)
    end
  end

  context 'when M, E/W did not play, bench has Dc, C/T' do
    # Main players absent: M (row0), E/W (row1)
    # Bench players: Dc(col0), C/T(col1)
    #
    #              Dc   C/T
    # M   (row0): 3.0   1.5  — Dc gives emergency sub at 3.0; C/T adjacent at 1.5
    # E/W (row1):  X    1.5  — Dc incompatible; T adjacent to W at 1.5
    #
    # Phase 2a: M→col1(C/T, 1.5); E/W→col1 taken, col0=X → unmatched.
    # Phase 2b: E/W displaces M via non-zero edge (1.5). M occupies col1 at 1.5 (non-zero),
    #   so next_zero_only=false — M may escape to col0(Dc, 3.0). Augment succeeds.
    # Result: M→Dc(3.0), E/W→C/T(1.5). Two matches wins over one match + lower malus.
    let(:grid) do
      [
        [3.0, 1.5], # M
        ['X', 1.5] # E/W
      ]
    end

    it 'matches both players' do
      assignments, = result
      expect(assignments.size).to eq(2)
    end

    it 'assigns M to Dc bench (col0, 3.0 malus)' do
      assignments, = result
      expect(assignments).to include([0, 0, 3.0])
    end

    it 'assigns E/W to C/T bench (col1, 1.5 malus)' do
      assignments, = result
      expect(assignments).to include([1, 1, 1.5])
    end

    it 'returns total malus of 4.5' do
      _, total = result
      expect(total).to eq(4.5)
    end
  end

  context 'when Dd, Dc, C/T did not play, bench has T/A, C, M/C, Dc, Dc/M, Dc' do
    # Main players absent: Dd (row0), Dc (row1), C/T (row2)
    # Bench players: T/A(col0), C(col1), M/C(col2), Dc(col3), Dc/M(col4), Dc(col5)
    #
    #              T/A   C   M/C   Dc  Dc/M  Dc
    # Dd  (row0):   X    X    X   1.5  1.5  1.5  — no native; only Dc-adjacent bench
    # Dc  (row1):   X    X   3.0   0    0    0   — native: Dc, Dc/M, Dc bench
    # C/T (row2):   0    0    0    X   1.5   X   — native: T/A(T∩CT), C, M/C(C∩CT)
    #
    # Dc and C/T have zero-malus options in non-overlapping bench slots.
    # Dd's only options (Dc-adjacent, 1.5) overlap with Dc's native slots —
    # but there are 3 native Dc slots and only 1 Dc player, so both Dc and Dd can match.
    # Correct: Dc→one of {col3,col4,col5}(0), C/T→one of {col0,col1,col2}(0),
    #          Dd→one of the remaining {col3,col4,col5}(1.5). Total: 1.5.
    let(:grid) do
      [
        ['X', 'X', 'X', 1.5, 1.5, 1.5], # Dd
        ['X', 'X', 3.0, 0, 0, 0], # Dc
        [0, 0, 0, 'X', 1.5, 'X'] # C/T
      ]
    end

    it 'matches all three players' do
      assignments, = result
      expect(assignments.size).to eq(3)
    end

    it 'assigns C/T to the earliest native bench slot (col0, zero-malus)' do
      assignments, = result
      expect(assignments).to include([2, 0, 0.0])
    end

    it 'assigns Dc to col3 or col4 (zero-malus)' do
      assignments, = result
      dc = assignments.find { |r, _c, _v| r == 1 }
      expect(dc[1]).to be_in([3, 4])
    end

    it 'assigns Dc with zero malus' do
      assignments, = result
      dc = assignments.find { |r, _c, _v| r == 1 }
      expect(dc[2]).to eq(0.0)
    end

    it 'assigns Dd to col3 or col4' do
      assignments, = result
      dd = assignments.find { |r, _c, _v| r == 0 }
      expect(dd[1]).to be_in([3, 4])
    end

    it 'assigns Dd and Dc to different columns' do
      assignments, = result
      dc_col = assignments.find { |r, _c, _v| r == 1 }[1]
      dd_col = assignments.find { |r, _c, _v| r == 0 }[1]
      expect(dd_col).not_to eq(dc_col)
    end

    it 'assigns Dd with 1.5 malus' do
      assignments, = result
      dd = assignments.find { |r, _c, _v| r == 0 }
      expect(dd[2]).to eq(1.5)
    end

    it 'does not use col5' do
      assignments, = result
      expect(assignments.map { |_r, c, _v| c }).not_to include(5)
    end

    it 'returns total malus of 1.5' do
      _, total = result
      expect(total).to eq(1.5)
    end
  end

  context 'when Dc, Dc, M, T, W, A/Pc did not play, bench has Dc, M, A, A, Pc, W, Dc' do
    # Main players absent: Dc (row0), Dc (row1), M (row2), T (row3), W (row4), A/Pc (row5)
    # Bench players: Dc(col0), M(col1), A(col2), A(col3), Pc(col4), W(col5), Dc(col6)
    #
    #              Dc   M    A    A    Pc   W    Dc
    # Dc  (row0):   0  3.0   X    X    X    X    0
    # Dc  (row1):   0  3.0   X    X    X    X    0
    # M   (row2):  3.0  0    X    X    X    X   3.0
    # T   (row3):   X   X   1.5  1.5  3.0  1.5   X
    # W   (row4):   X   X   3.0  3.0  3.0   0    X
    # A/Pc(row5):   X   X    0    0    0   3.0   X
    #
    # Phase 1: Dc→col0(0), Dc→col6(0), M→col1(0), W→col5(0), A/Pc→col2(0). T unmatched.
    # Phase 2a: T tries col2(taken by A/Pc), col3(free) → T→col3(1.5).
    # A/Pc takes the earliest native slot (col2), forcing T to col3 (second A bench).
    # col4 (Pc bench) is not needed — all 6 players match. Total: 1.5.
    let(:grid) do
      [
        [0, 3.0, 'X', 'X', 'X', 'X', 0], # Dc
        [0, 3.0, 'X', 'X', 'X', 'X', 0], # Dc
        [3.0, 0, 'X', 'X', 'X', 'X', 3.0], # M
        ['X', 'X', 1.5, 1.5, 3.0, 1.5, 'X'], # T
        ['X', 'X', 3.0, 3.0, 3.0, 0, 'X'], # W
        ['X', 'X', 0, 0, 0, 3.0, 'X'] # A/Pc
      ]
    end

    it 'matches all six players' do
      assignments, = result
      expect(assignments.size).to eq(6)
    end

    it 'assigns five substitutions at zero malus' do
      assignments, = result
      expect(assignments.count { |_r, _c, v| v.zero? }).to eq(5)
    end

    it 'assigns A/Pc to the earliest native slot (col2, zero-malus)' do
      assignments, = result
      expect(assignments).to include([5, 2, 0.0])
    end

    it 'assigns T to col3 (1.5 malus) as col2 is occupied by A/Pc' do
      assignments, = result
      expect(assignments).to include([3, 3, 1.5])
    end

    it 'does not use col4 (Pc bench)' do
      assignments, = result
      expect(assignments.map { |_r, c, _v| c }).not_to include(4)
    end

    it 'returns total malus of 1.5' do
      _, total = result
      expect(total).to eq(1.5)
    end
  end

  # Squeezing a tier can want a column another row of the same tier already holds. The occupant is
  # not simply evicted: it is moved to a free column strictly between the target and the column the
  # mover is leaving, so the sum of column indices still falls. Without that escape hop the pair
  # would stay where it is.
  context 'when a tier column is freed by its occupant escaping to a closer free column' do
    let(:grid) { [[1.5, 1.5, 'X', 'X'], [1.5, 3.0, 1.5, 'X'], ['X', 3.0, 1.5, 1.5]] }

    it 'matches all three rows' do
      assignments, = result
      expect(assignments.size).to eq(3)
    end

    it 'keeps every match inside the 1.5 tier' do
      assignments, = result
      expect(assignments.map { |_r, _c, v| v }).to all(eq(1.5))
    end

    it 'gives row 1 the column row 0 vacated' do
      assignments, = result
      expect(assignments).to include([1, 0, 1.5])
    end

    it 'leaves the last column unused, the squeeze having pulled everyone left' do
      assignments, = result
      expect(assignments.map { |_r, c, _v| c }).not_to include(3)
    end
  end

  # `squeeze_tier` dismantles a tier and rebuilds it, and rolls back if a row comes out unmatched.
  # That cannot happen through `call`: the assignment it just took apart is itself a valid matching
  # over the same rows and columns, so the augmenting search can always at least restore it — checked
  # exhaustively over all 262,144 possible 3x3 grids and 200,000 random ones up to 7x7. The guard is
  # there in case that invariant is ever broken, so it is tested by breaking it.
  context 'when a tier rebuild loses a row' do
    let(:grid) { [[0, 1.5], [1.5, 0]] }

    before do
      allow_any_instance_of(described_class).to receive(:greedy_assign_tier) { |_, idxs, _| idxs }
      allow_any_instance_of(described_class).to receive(:augment_tier).and_return(false)
    end

    it 'restores the assignment it had before the squeeze' do
      assignments, = result
      expect(assignments).to contain_exactly([0, 0, 0.0], [1, 1, 0.0])
    end

    it 'keeps the total malus it had before the squeeze' do
      _, total = result
      expect(total).to eq(0.0)
    end
  end

  # From match 95771 (Modena D1, round 16). Four starters did not play; the bench, in the order the
  # manager arranged it, was #1 Por, #5 Ds/E, #6 Dc, #7 Dc (the rest could not reach any empty slot).
  # Both Dc players fit the empty Dc slot for nothing and the empty M/C slot for 3.0, so the total
  # is 4.5 whichever way round they go — and the bench order is then the only thing left to decide
  # it. The manager had put #6 above #7 and expected him at centre back.
  #
  # `squeeze` could not do it: it reorders inside one malus tier only, and the column it wanted was
  # held by the M/C row, which sits in another. The round went out with #7 at centre back, costing
  # the team 2.5 points and a goal.
  context 'when an earlier bench slot is held by a row from another tier' do
    let(:grid) do
      [
        [0, 'X', 'X', 'X', 'X', 'X'], # Por
        ['X', 'X', 'X', 1.5, 0, 0], # Dc
        ['X', 'X', 'X', 1.5, 3.0, 3.0], # M/C
        ['X', 'X', 'X', 1.5, 'X', 'X'] # C
      ]
    end

    it 'gives the earlier bench player to the slot that costs nothing' do
      assignments, = result

      expect(assignments).to contain_exactly([0, 0, 0.0], [1, 4, 0.0], [2, 5, 3.0], [3, 3, 1.5])
    end

    it 'does not pay more for the order' do
      _, total = result

      expect(total).to eq(4.5)
    end
  end

  # The swap is only allowed when it is free. Here moving row 1 to column 0 would cost row 0 more
  # than it saves, so the order must give way to the malus.
  context 'when taking the earlier bench slot would raise somebody else malus' do
    let(:grid) { [[0, 3.0], [1.5, 1.5]] }

    it 'keeps the cheaper assignment rather than the earlier column' do
      assignments, = result

      expect(assignments).to contain_exactly([0, 0, 0.0], [1, 1, 1.5])
    end
  end
end
