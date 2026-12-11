// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.22;

import "../OptLotteryPayable.sol";

contract OptLotteryPayableExposed is OptLotteryPayable {
    constructor(uint256 p) OptLotteryPayable(p) {}

    function getCommit(address a) external view returns (bytes32) {
        return commits[a];
    }

    function getReveal(address a) external view returns (uint256) {
        return reveals[a];
    }

    function hasComplaint(address a) external view returns (bool) {
        return complaints[a];
    }

    function getCompCount() external view returns (uint256) {
        return compCount;
    }

    function revealedLength() external view returns (uint256) {
        return revealed.length;
    }

    function revealedAt(uint256 i) external view returns (address) {
        return revealed[i];
    }

    function getWinner() external view returns (address) {
        return winner;
    }

    function getTimes() external view returns (uint256, uint256, uint256, uint256, uint256) {
        return (startTime, revealTime, complainTime, resolveTime, endTime);
    }
}

contract Player {
    OptLotteryPayableExposed internal immutable lot;

    constructor(OptLotteryPayableExposed l) {
        lot = l;
    }

    function startLottery() external {
        lot.startLottery();
    }

    function commit(bytes32 c) external {
        lot.commit(c);
    }

    function reveal(uint256 x) external {
        lot.reveal(x);
    }

    function complain(address u) external {
        lot.complain(u);
    }

    function resolve(uint256 x) external {
        lot.resolve(x);
    }

    function endLottery() external {
        lot.endLottery();
    }
}

contract OptLotteryPayableHarness {
    uint256 internal constant PERIOD = 1 days;
    uint256 internal constant N = 3;
    address internal constant OUTSIDER = address(0xdead);

    OptLotteryPayableExposed internal lot;
    Player[N] internal players;

    bool internal running;
    uint256 internal tStart;
    uint256 internal tReveal;
    uint256 internal tComplain;
    uint256 internal tResolve;
    uint256 internal tEnd;

    bool[N] internal committed;
    bool[N] internal hasRevealed;
    bool[N] internal complained;
    uint256[N] internal secret;
    uint256[N] internal opening;
    uint256[] internal revealOrder;
    address internal expectedWinner;

    constructor() {
        lot = new OptLotteryPayableExposed(PERIOD);
        for (uint256 i = 0; i < N; i++) {
            players[i] = new Player(lot);
        }
    }

    function _player(uint8 p) internal pure returns (uint256) {
        return p % N;
    }

    function _target(uint8 t) internal pure returns (uint256) {
        return t % (N + 1);
    }

    function _addr(uint256 i) internal view returns (address) {
        return i < N ? address(players[i]) : OUTSIDER;
    }

    function _hash(uint256 x) internal pure returns (bytes32) {
        return keccak256(abi.encode(x));
    }

    function _inCommit() internal view returns (bool) {
        return running && block.timestamp >= tStart && block.timestamp < tReveal;
    }

    function _inReveal() internal view returns (bool) {
        return running && block.timestamp >= tReveal && block.timestamp < tComplain;
    }

    function _inComplain() internal view returns (bool) {
        return running && block.timestamp >= tComplain && block.timestamp < tResolve;
    }

    function _inResolve() internal view returns (bool) {
        return running && block.timestamp >= tResolve && block.timestamp < tEnd;
    }

    function _afterEnd() internal view returns (bool) {
        return running && block.timestamp >= tEnd;
    }

    function _isCheater(uint256 t) internal view returns (bool) {
        return t < N && hasRevealed[t] && _hash(opening[t]) != _hash(secret[t]);
    }

    function _isHonestRevealer(uint256 t) internal view returns (bool) {
        return t < N && hasRevealed[t] && _hash(opening[t]) == _hash(secret[t]);
    }

    function _commitTaken(uint256 x) internal view returns (bool) {
        for (uint256 j = 0; j < N; j++) {
            if (committed[j] && secret[j] == x) return true;
        }
        return false;
    }

    function _pendingComplaints() internal view returns (bool) {
        for (uint256 i = 0; i < N; i++) {
            if (complained[i]) return true;
        }
        return false;
    }

    function _expectedWinner() internal view returns (address) {
        uint256 n = revealOrder.length;
        if (n == 0) return address(0);
        uint256 total;
        unchecked {
            for (uint256 k = 0; k < n; k++) {
                total += opening[revealOrder[k]];
            }
        }
        return address(players[revealOrder[total % n]]);
    }

    function _resetGhost() internal {
        running = false;
        tStart = 0;
        tReveal = 0;
        tComplain = 0;
        tResolve = 0;
        tEnd = 0;
        for (uint256 i = 0; i < N; i++) {
            committed[i] = false;
            hasRevealed[i] = false;
            complained[i] = false;
            secret[i] = 0;
            opening[i] = 0;
        }
        delete revealOrder;
    }

    function act_startLottery(uint8 p) public {
        bool wasRunning = running;
        try players[_player(p)].startLottery() {
            assert(!wasRunning);
            running = true;
            tStart = block.timestamp;
            tReveal = tStart + PERIOD;
            tComplain = tReveal + PERIOD;
            tResolve = tComplain + PERIOD;
            tEnd = tResolve + PERIOD;
            (uint256 s, uint256 r, uint256 c, uint256 rs, uint256 e) = lot.getTimes();
            assert(s == tStart && r == tReveal && c == tComplain && rs == tResolve && e == tEnd);
        } catch {
            assert(wasRunning);
        }
    }

    function act_commit(uint8 p, uint256 x) public {
        uint256 i = _player(p);
        if (!_inCommit() || committed[i] || _commitTaken(x)) return;
        bytes32 c = _hash(x);
        try players[i].commit(c) {
            assert(lot.getCommit(_addr(i)) == c);
            committed[i] = true;
            secret[i] = x;
        } catch {
            assert(false);
        }
    }

    function prop_commitOnlyInCommitPhase(uint8 p, uint256 x) public {
        if (_inCommit()) return;
        try players[_player(p)].commit(_hash(x)) {
            assert(false);
        } catch {}
    }

    function prop_noDoubleCommit(uint8 p, uint256 x) public {
        uint256 i = _player(p);
        if (!_inCommit() || !committed[i]) return;
        try players[i].commit(_hash(x)) {
            assert(false);
        } catch {}
    }

    function prop_noCopiedCommitment(uint8 p, uint8 q) public {
        uint256 i = _player(p);
        uint256 j = _player(q);
        if (!_inCommit() || i == j || committed[i] || !committed[j]) return;
        try players[i].commit(_hash(secret[j])) {
            assert(false);
        } catch {}
    }

    function act_reveal(uint8 p, uint256 x, bool honest) public {
        uint256 i = _player(p);
        if (!_inReveal() || !committed[i] || hasRevealed[i]) return;
        uint256 v = honest ? secret[i] : x;
        uint256 lenBefore = lot.revealedLength();
        try players[i].reveal(v) {
            assert(lot.getReveal(_addr(i)) == v);
            assert(lot.revealedLength() == lenBefore + 1);
            assert(lot.revealedAt(lenBefore) == _addr(i));
            hasRevealed[i] = true;
            opening[i] = v;
            revealOrder.push(i);
        } catch {
            assert(false);
        }
    }

    function prop_revealOnlyInRevealPhase(uint8 p, uint256 x) public {
        if (_inReveal()) return;
        try players[_player(p)].reveal(x) {
            assert(false);
        } catch {}
    }

    function prop_revealRequiresCommit(uint8 p, uint256 x) public {
        uint256 i = _player(p);
        if (!_inReveal() || committed[i]) return;
        try players[i].reveal(x) {
            assert(false);
        } catch {}
    }

    function prop_noDoubleReveal(uint8 p, uint256 x) public {
        uint256 i = _player(p);
        if (!_inReveal() || !hasRevealed[i]) return;
        try players[i].reveal(x) {
            assert(false);
        } catch {}
    }

    function _complain(uint8 who, address target) internal returns (bool) {
        uint256 w = who % (N + 1);
        if (w < N) {
            try players[w].complain(target) {
                return true;
            } catch {
                return false;
            }
        }
        try lot.complain(target) {
            return true;
        } catch {
            return false;
        }
    }

    function prop_complainOnlyInComplainPhase(uint8 who, uint8 t) public {
        if (_inComplain()) return;
        assert(!_complain(who, _addr(_target(t))));
    }

    function prop_cheaterIsRecorded(uint8 who, uint8 t) public {
        uint256 j = _target(t);
        if (!_inComplain() || !_isCheater(j) || complained[j]) return;
        uint256 before = lot.getCompCount();
        assert(_complain(who, _addr(j)));
        assert(lot.hasComplaint(_addr(j)));
        assert(lot.getCompCount() == before + 1);
        complained[j] = true;
    }

    function prop_honestNotRecorded(uint8 who, uint8 t) public {
        uint256 j = _target(t);
        if (!_inComplain() || !_isHonestRevealer(j)) return;
        uint256 before = lot.getCompCount();
        if (_complain(who, _addr(j))) {
            assert(!lot.hasComplaint(_addr(j)));
            assert(lot.getCompCount() == before);
        }
    }

    function prop_nonRevealerNotRecorded(uint8 who, uint8 t) public {
        uint256 j = _target(t);
        if (!_inComplain() || (j < N && hasRevealed[j])) return;
        uint256 before = lot.getCompCount();
        if (_complain(who, _addr(j))) {
            assert(!lot.hasComplaint(_addr(j)));
            assert(lot.getCompCount() == before);
        }
    }

    function prop_noDoubleComplaint(uint8 who, uint8 t) public {
        uint256 j = _target(t);
        if (!_inComplain() || j >= N || !complained[j]) return;
        uint256 before = lot.getCompCount();
        if (_complain(who, _addr(j))) {
            assert(lot.hasComplaint(_addr(j)));
            assert(lot.getCompCount() == before);
        }
    }

    function prop_resolveOnlyInResolvePhase(uint8 p, uint256 x) public {
        if (_inResolve()) return;
        try players[_player(p)].resolve(x) {
            assert(false);
        } catch {}
    }

    function prop_resolveCorrectClears(uint8 p) public {
        uint256 i = _player(p);
        if (!_inResolve() || !complained[i]) return;
        uint256 before = lot.getCompCount();
        try players[i].resolve(secret[i]) {
            assert(!lot.hasComplaint(_addr(i)));
            assert(lot.getCompCount() == before - 1);
            assert(lot.getReveal(_addr(i)) == secret[i]);
            complained[i] = false;
            opening[i] = secret[i];
        } catch {
            assert(false);
        }
    }

    function prop_resolveWrongKeepsComplaint(uint8 p, uint256 x) public {
        uint256 i = _player(p);
        if (!_inResolve() || !complained[i] || _hash(x) == _hash(secret[i])) return;
        uint256 before = lot.getCompCount();
        try players[i].resolve(x) {
            assert(lot.hasComplaint(_addr(i)));
            assert(lot.getCompCount() == before);
            assert(lot.getReveal(_addr(i)) == opening[i]);
        } catch {}
    }

    function prop_resolveOnlyIfComplained(uint8 p, uint256 x, bool honest) public {
        uint256 i = _player(p);
        if (!_inResolve() || complained[i]) return;
        uint256 v = (honest && committed[i]) ? secret[i] : x;
        uint256 before = lot.getCompCount();
        uint256 revealBefore = lot.getReveal(_addr(i));
        try players[i].resolve(v) {
            assert(lot.getCompCount() == before);
            assert(lot.getReveal(_addr(i)) == revealBefore);
        } catch {}
    }

    function prop_endOnlyAfterEndTime(uint8 p) public {
        if (_afterEnd()) return;
        try players[_player(p)].endLottery() {
            assert(false);
        } catch {}
    }

    function prop_noWinnerWithPendingComplaints(uint8 p) public {
        if (!_afterEnd() || !_pendingComplaints()) return;
        try players[_player(p)].endLottery() {
            assert(false);
        } catch {}
    }

    function act_endLottery(uint8 p) public {
        if (!_afterEnd() || _pendingComplaints()) return;
        address expected = _expectedWinner();
        try players[_player(p)].endLottery() {
            expectedWinner = expected;
            _resetGhost();
        } catch {
            assert(false);
        }
    }

    function inv_winnerIsCorrect() public {
        assert(lot.getWinner() == expectedWinner);
    }

    function inv_noDuplicateParticipants() public {
        uint256 n = lot.revealedLength();
        for (uint256 a = 0; a < n; a++) {
            for (uint256 b = a + 1; b < n; b++) {
                assert(lot.revealedAt(a) != lot.revealedAt(b));
            }
        }
    }

    function inv_revealedAreCommitted() public {
        uint256 n = lot.revealedLength();
        for (uint256 k = 0; k < n; k++) {
            address r = lot.revealedAt(k);
            bool found = false;
            for (uint256 i = 0; i < N; i++) {
                if (r == address(players[i]) && committed[i] && hasRevealed[i]) found = true;
            }
            assert(found);
        }
    }

    function inv_complaintsAreJustified() public {
        for (uint256 t = 0; t <= N; t++) {
            address a = _addr(t);
            if (lot.hasComplaint(a)) {
                assert(t < N && hasRevealed[t]);
                assert(_hash(lot.getReveal(a)) != lot.getCommit(a));
            }
        }
    }

    function inv_compCountMatchesComplaints() public {
        uint256 count = 0;
        for (uint256 t = 0; t <= N; t++) {
            if (lot.hasComplaint(_addr(t))) count++;
        }
        assert(lot.getCompCount() == count);
    }

    function inv_timesMatchPhase() public {
        (uint256 s, uint256 r, uint256 c, uint256 rs, uint256 e) = lot.getTimes();
        assert(s == tStart && r == tReveal && c == tComplain && rs == tResolve && e == tEnd);
    }

    function inv_idleStateIsClean() public {
        if (running) return;
        assert(lot.revealedLength() == 0);
        assert(lot.getCompCount() == 0);
        for (uint256 i = 0; i < N; i++) {
            address a = _addr(i);
            assert(lot.getCommit(a) == bytes32(0));
            assert(lot.getReveal(a) == 0);
            assert(!lot.hasComplaint(a));
        }
    }
}
