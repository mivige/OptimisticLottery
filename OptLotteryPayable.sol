// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.22;

contract OptLotteryPayable {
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

function commit(bytes32 y) public {
  require(startTime != 0);
  require(block.timestamp >= startTime && block.timestamp < revealTime);
  require(commits[msg.sender] == 0);
  require(!usedCommits[y]);
  usedCommits[y] = true;
  commits[msg.sender] = y;
  committed.push(msg.sender);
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
  require(startTime != 0);
  require(block.timestamp >= complainTime && block.timestamp < resolveTime);
  require(hasRevealed[usr]);
  require(!complaints[usr]);
  uint rev = reveals[usr];
  require(keccak256(abi.encode(rev)) != commits[usr]);
  complaints[usr] = true;
  compCount++;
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
  require(compCount == 0);
  uint n = revealed.length;
  if (n == 0) {
    winner = address(0);
  } else {
    uint total = 0;
    unchecked {
      for (uint i = 0; i < n; i++)
        total += reveals[revealed[i]];
    }
    winner = revealed[total % n];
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

}
