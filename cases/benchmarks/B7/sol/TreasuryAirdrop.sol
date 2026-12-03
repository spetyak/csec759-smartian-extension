pragma solidity ^0.4.25;

/**
 * TreasuryAirdrop
 *
 * An ERC20 token whose marketing treasury hands out a fixed promotional amount
 * to each address supplied by the operator. The distribution loop is the
 * historical pattern seen in several 2018 token contracts: the credit side of
 * the transfer is checked, the debit side is not.
 */

library SafeMath {
    function add(uint256 a, uint256 b) internal pure returns (uint256) {
        uint256 c = a + b;
        require(c >= a, "SafeMath: addition overflow");
        return c;
    }

    function sub(uint256 a, uint256 b) internal pure returns (uint256) {
        require(b <= a, "SafeMath: subtraction underflow");
        return a - b;
    }

    function mul(uint256 a, uint256 b) internal pure returns (uint256) {
        if (a == 0) {
            return 0;
        }
        uint256 c = a * b;
        require(c / a == b, "SafeMath: multiplication overflow");
        return c;
    }

    function div(uint256 a, uint256 b) internal pure returns (uint256) {
        require(b > 0, "SafeMath: division by zero");
        return a / b;
    }
}

contract Ownable {
    address public owner;

    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    constructor() public {
        owner = msg.sender;
    }

    modifier onlyOwner() {
        require(msg.sender == owner, "Ownable: caller is not the owner");
        _;
    }

    function transferOwnership(address newOwner) public onlyOwner {
        require(newOwner != address(0), "Ownable: new owner is the zero address");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }
}

contract Pausable is Ownable {
    bool public paused;

    event Paused(address account);
    event Unpaused(address account);

    modifier whenNotPaused() {
        require(!paused, "Pausable: paused");
        _;
    }

    function pause() public onlyOwner {
        paused = true;
        emit Paused(msg.sender);
    }

    function unpause() public onlyOwner {
        paused = false;
        emit Unpaused(msg.sender);
    }
}

contract TreasuryAirdrop is Pausable {
    using SafeMath for uint256;

    string public constant name = "Meridian Network Token";
    string public constant symbol = "MRDN";
    uint8 public constant decimals = 18;

    // 1,000,000 MRDN are minted into the marketing treasury at deployment.
    uint256 public constant TREASURY_ALLOCATION = 1000000 * 10 ** 18;
    // Every airdropped address receives a flat 500 MRDN.
    uint256 public constant AIRDROP_AMOUNT = 500 * 10 ** 18;

    uint256 public totalSupply_;
    uint256 public airdropCount;
    address public treasury;

    mapping(address => uint256) internal balances;
    mapping(address => mapping(address => uint256)) internal allowed;
    mapping(address => bool) public claimed;
    mapping(address => bool) public blacklisted;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event AirdropSent(address indexed recipient, uint256 value);
    event Blacklisted(address indexed account, bool status);

    constructor() public {
        treasury = msg.sender;
        balances[msg.sender] = TREASURY_ALLOCATION;
        totalSupply_ = TREASURY_ALLOCATION;
        emit Transfer(address(0), msg.sender, TREASURY_ALLOCATION);
    }

    function totalSupply() public view returns (uint256) {
        return totalSupply_;
    }

    function balanceOf(address account) public view returns (uint256) {
        return balances[account];
    }

    function allowance(address holder, address spender) public view returns (uint256) {
        return allowed[holder][spender];
    }

    function transfer(address to, uint256 value) public whenNotPaused returns (bool) {
        require(to != address(0), "transfer to the zero address");
        require(!blacklisted[msg.sender], "sender is blacklisted");
        require(value <= balances[msg.sender], "insufficient balance");
        balances[msg.sender] = balances[msg.sender].sub(value);
        balances[to] = balances[to].add(value);
        emit Transfer(msg.sender, to, value);
        return true;
    }

    function approve(address spender, uint256 value) public whenNotPaused returns (bool) {
        allowed[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) public whenNotPaused returns (bool) {
        require(to != address(0), "transfer to the zero address");
        require(!blacklisted[from], "holder is blacklisted");
        require(value <= balances[from], "insufficient balance");
        require(value <= allowed[from][msg.sender], "insufficient allowance");
        balances[from] = balances[from].sub(value);
        balances[to] = balances[to].add(value);
        allowed[from][msg.sender] = allowed[from][msg.sender].sub(value);
        emit Transfer(from, to, value);
        return true;
    }

    function increaseApproval(address spender, uint256 addedValue) public returns (bool) {
        allowed[msg.sender][spender] = allowed[msg.sender][spender].add(addedValue);
        emit Approval(msg.sender, spender, allowed[msg.sender][spender]);
        return true;
    }

    function decreaseApproval(address spender, uint256 subtractedValue) public returns (bool) {
        uint256 current = allowed[msg.sender][spender];
        if (subtractedValue >= current) {
            allowed[msg.sender][spender] = 0;
        } else {
            allowed[msg.sender][spender] = current - subtractedValue;
        }
        emit Approval(msg.sender, spender, allowed[msg.sender][spender]);
        return true;
    }

    function setBlacklisted(address account, bool status) public onlyOwner {
        blacklisted[account] = status;
        emit Blacklisted(account, status);
    }

    function burn(uint256 value) public returns (bool) {
        require(value <= balances[msg.sender], "burn exceeds balance");
        balances[msg.sender] = balances[msg.sender].sub(value);
        totalSupply_ = totalSupply_.sub(value);
        emit Transfer(msg.sender, address(0), value);
        return true;
    }

    /**
     * Hand out AIRDROP_AMOUNT to every address in the list. The recipient side
     * uses SafeMath, but the treasury side is a bare subtraction, so once the
     * treasury has been drained the next iteration wraps its balance around to
     * near 2**256.
     */
    function airdropTokens(address[] recipients) public onlyOwner whenNotPaused returns (bool) {
        for (uint256 i = 0; i < recipients.length; i++) {
            address recipient = recipients[i];
            balances[treasury] -= AIRDROP_AMOUNT;
            balances[recipient] = balances[recipient].add(AIRDROP_AMOUNT);
            claimed[recipient] = true;
            airdropCount++;
            emit Transfer(treasury, recipient, AIRDROP_AMOUNT);
            emit AirdropSent(recipient, AIRDROP_AMOUNT);
        }
        return true;
    }

    function remainingAirdrops() public view returns (uint256) {
        return balances[treasury] / AIRDROP_AMOUNT;
    }

    function treasuryBalance() public view returns (uint256) {
        return balances[treasury];
    }

    function hasClaimed(address account) public view returns (bool) {
        return claimed[account];
    }
}
