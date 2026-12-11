// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.22;

contract OptLotteryPayable {
uint256 constant FEE = 0.1 ether;
uint256 constant COMPENSATION = 0.01 ether;
uint256 constant GAS_OVERHEAD = 21000 + 12500;

uint256 pot;
mapping (address => uint) prizes;
mapping (address => bytes32) commits;
mapping (address => uint) reveals;
mapping (address => bool) complaints;
mapping (address => bool) hasRevealed;
mapping (bytes32 => bool) usedCommits;
uint256 compCount;
address[] revealed;
address[] committed;

uint256 startTime;
uint256 revealTime;
uint256 complainTime;
uint256 resolveTime;
uint256 endTime;
uint256 period;
address winner;

 constructor(uint p) {
  period = p;
  startTime = 0;
  endTime = 0;
  complainTime = 0;
  compCount = 0;
 }

function startLottery() public {
  require (startTime == 0);
  startTime = block.timestamp;
  revealTime = startTime+period;
  complainTime = revealTime+period;
  resolveTime = complainTime+period;
  endTime = resolveTime+period;
}

function commit(bytes32 y) public payable {
  require(msg.value == FEE);
  require(startTime != 0);
  require(block.timestamp >= startTime && block.timestamp < revealTime);
  require(commits[msg.sender] == 0);
  require(!usedCommits[y]);
  usedCommits[y] = true;
  commits[msg.sender] = y;
  committed.push(msg.sender);
  pot += msg.value;
}

function reveal(uint256 rev) public {
  require(startTime != 0);
  require(block.timestamp >= revealTime && block.timestamp < complainTime);
  require(commits[msg.sender] != 0);
  require(!hasRevealed[msg.sender]);
  hasRevealed[msg.sender] = true;
  revealed.push(msg.sender);
  reveals[msg.sender] = uint(rev);
}

function complain(address usr) public {
  uint gasStart = gasleft();
  require(startTime != 0);
  require(block.timestamp >= complainTime && block.timestamp < resolveTime);
  require(hasRevealed[usr]);
  require(!complaints[usr]);
  uint rev = reveals[usr];
  require(keccak256(abi.encode(rev)) != commits[usr]);
  complaints[usr] = true;
  compCount++;
  uint refund = COMPENSATION + (gasStart - gasleft() + GAS_OVERHEAD) * tx.gasprice;
  if (refund > FEE) refund = FEE;
  pot -= refund;
  (bool ok, ) = msg.sender.call{value: refund}("");
  require(ok);
}

function resolve(uint rev) public {
  require(startTime != 0);
  require(block.timestamp >= resolveTime && block.timestamp < endTime);
  require(complaints[msg.sender]);
  if (keccak256(abi.encode(rev))==commits[msg.sender]) {
    complaints[msg.sender] = false;
    reveals[msg.sender] = rev;
    compCount--;
  }
}

function endLottery() public {
  require(startTime != 0);
  require(block.timestamp >= endTime);
  uint m = 0;
  uint total = 0;
  for (uint i = 0; i < revealed.length; i++) {
    address p = revealed[i];
    if (!complaints[p]) {
      revealed[m] = p;
      m++;
      unchecked { total += reveals[p]; }
    }
  }
  if (m == 0) {
    winner = address(0);
  } else {
    winner = revealed[total % m];
    prizes[winner] += pot;
    pot = 0;
  }
  for (uint i = 0; i < committed.length; i++) {
    address a = committed[i];
    delete usedCommits[commits[a]];
    delete commits[a];
    delete reveals[a];
    delete hasRevealed[a];
    delete complaints[a];
  }
  delete committed;
  delete revealed;
  compCount = 0;
  startTime = 0;
  revealTime = 0;
  complainTime = 0;
  resolveTime = 0;
  endTime = 0;
}

function withdraw() public {
  uint amount = prizes[msg.sender];
  require(amount > 0);
  prizes[msg.sender] = 0;
  (bool ok, ) = msg.sender.call{value: amount}("");
  require(ok);
}

}
