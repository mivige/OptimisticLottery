pragma solidity ^0.8.22;
// SPDX-License-Identifier: UNLICENSED

contract OptLottery {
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

// Initialize the contract with the lottery period.
 constructor(uint p) {
  period = p;
  startTime = 0;
  endTime = 0;
  complainTime = 0;
  compCount = 0;
 } 


//If the lottery has not started, anyone can invoke a new lottery.
function startLottery() public {
  require (startTime == 0);
  //startTime current time. Users send their committed value
  startTime = block.timestamp;
  //revealTime  time for revealing. User reveal their value
  revealTime = startTime+period;
  //complainTime  time for complaining. User complains if some opening is invalid
  complainTime = revealTime+period;
  //resolveTime  time for resolving compalaints. User provide the correct value
  resolveTime = complainTime+period;
  //endTime a winner can be computed
  endTime = resolveTime+period;
}

//A user send his own commitment. 
function commit(bytes32 y) public {
  require(startTime != 0);
  require(block.timestamp >= startTime && block.timestamp < revealTime);
  require(commits[msg.sender] == 0);
  require(!usedCommits[y]);
  usedCommits[y] = true;
  commits[msg.sender] = y;
  committed.push(msg.sender);
}

//A  user who sent his own commitment, sends the revealing value.
function reveal(uint256 rev) public {
  require(startTime != 0);
  require(block.timestamp >= revealTime && block.timestamp < complainTime);
  require(commits[msg.sender] != 0);
  require(!hasRevealed[msg.sender]);
  hasRevealed[msg.sender] = true;
  revealed.push(msg.sender);
  reveals[msg.sender] = uint(rev);
  
}

//Any blockchain user can file a complaint w.r.t. a fake opening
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

//A user in the complaint list can provide a correct opening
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

//Ends the lottery and computes the winner. If complaints are not resolved, the winner is not declared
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
