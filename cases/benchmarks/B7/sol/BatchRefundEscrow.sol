pragma solidity ^0.4.25;

/**
 * BatchRefundEscrow
 *
 * Escrow for a cancelled token sale. The operator refunds buyers in bulk and
 * the contract places no cap on the list, so the escrow can be driven past
 * zero inside a single large call as well as across several smaller ones.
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
}

contract Ownable {
    address public owner;

    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    constructor() public {
        owner = msg.sender;
    }

    modifier onlyOwner() {
        require(msg.sender == owner, "caller is not the owner");
        _;
    }

    function transferOwnership(address newOwner) public onlyOwner {
        require(newOwner != address(0), "new owner is the zero address");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }
}

contract BatchRefundEscrow is Ownable {
    using SafeMath for uint256;

    enum State { Open, Refunding, Closed }

    struct Deposit {
        uint256 amount;
        uint256 depositedAt;
        uint256 refunded;
        bool whitelisted;
    }

    string public constant name = "Arclight Sale Escrow";

    // 2,500 ether was raised and is held for refunds.
    uint256 public constant ESCROW_BALANCE = 2500 ether;
    // Each buyer is refunded a flat 0.25 ether ticket.
    uint256 public constant REFUND_TICKET = 0.25 ether;
    uint256 public constant MIN_DEPOSIT = 0.05 ether;

    State public state;
    uint256 public escrowBalance;
    uint256 public totalRefunded;
    uint256 public refundedTickets;
    uint256 public batchCount;
    uint256 public depositorCount;
    address public arbiter;

    mapping(address => Deposit) public deposits;
    mapping(address => uint256) public refundCredit;
    mapping(address => bool) public refundBlocked;

    event StateChanged(State previous, State current);
    event Deposited(address indexed buyer, uint256 amount);
    event Refunded(address indexed buyer, uint256 amount);
    event BatchProcessed(uint256 indexed batch, uint256 count, uint256 remaining);
    event RefundBlocked(address indexed buyer, bool blocked);
    event ArbiterChanged(address indexed arbiter);

    modifier inState(State expected) {
        require(state == expected, "unexpected escrow state");
        _;
    }

    modifier onlyOperator() {
        require(msg.sender == owner || msg.sender == arbiter, "not authorised");
        _;
    }

    constructor() public {
        escrowBalance = ESCROW_BALANCE;
        arbiter = msg.sender;
        state = State.Refunding;
    }

    function setArbiter(address newArbiter) public onlyOwner {
        require(newArbiter != address(0), "zero address");
        arbiter = newArbiter;
        emit ArbiterChanged(newArbiter);
    }

    function setState(State newState) public onlyOwner {
        emit StateChanged(state, newState);
        state = newState;
    }

    function recordDeposit(address buyer, uint256 amount) public onlyOwner inState(State.Open) {
        require(buyer != address(0), "zero address");
        require(amount >= MIN_DEPOSIT, "deposit below minimum");
        if (deposits[buyer].amount == 0) {
            depositorCount++;
        }
        deposits[buyer].amount = deposits[buyer].amount.add(amount);
        deposits[buyer].depositedAt = block.timestamp;
        escrowBalance = escrowBalance.add(amount);
        emit Deposited(buyer, amount);
    }

    function blockRefund(address buyer, bool blocked) public onlyOperator {
        refundBlocked[buyer] = blocked;
        emit RefundBlocked(buyer, blocked);
    }

    /**
     * Refund a flat ticket to every buyer in the list. The buyer's credit is
     * added with SafeMath, but the escrow is debited with a bare subtraction,
     * so the iteration after the escrow reaches zero wraps escrowBalance around
     * to near 2**256 and the refund run continues indefinitely.
     */
    function processRefunds(address[] buyers) public onlyOperator inState(State.Refunding) returns (uint256) {
        require(buyers.length > 0, "empty batch");
        for (uint256 i = 0; i < buyers.length; i++) {
            address buyer = buyers[i];
            escrowBalance -= REFUND_TICKET;
            refundCredit[buyer] = refundCredit[buyer].add(REFUND_TICKET);
            deposits[buyer].refunded = deposits[buyer].refunded.add(REFUND_TICKET);
            totalRefunded = totalRefunded.add(REFUND_TICKET);
            refundedTickets++;
            emit Refunded(buyer, REFUND_TICKET);
        }
        batchCount++;
        emit BatchProcessed(batchCount, buyers.length, escrowBalance);
        return escrowBalance;
    }

    function refundSingle(address buyer) public onlyOperator inState(State.Refunding) returns (bool) {
        require(!refundBlocked[buyer], "refund is blocked");
        require(escrowBalance >= REFUND_TICKET, "escrow exhausted");
        escrowBalance = escrowBalance.sub(REFUND_TICKET);
        refundCredit[buyer] = refundCredit[buyer].add(REFUND_TICKET);
        totalRefunded = totalRefunded.add(REFUND_TICKET);
        refundedTickets++;
        emit Refunded(buyer, REFUND_TICKET);
        return true;
    }

    function claimRefund() public returns (uint256) {
        require(!refundBlocked[msg.sender], "refund is blocked");
        uint256 amount = refundCredit[msg.sender];
        require(amount > 0, "nothing to claim");
        refundCredit[msg.sender] = 0;
        emit Refunded(msg.sender, amount);
        return amount;
    }

    function ticketsRemaining() public view returns (uint256) {
        return escrowBalance / REFUND_TICKET;
    }

    function depositOf(address buyer) public view returns (uint256) {
        return deposits[buyer].amount;
    }

    function creditOf(address buyer) public view returns (uint256) {
        return refundCredit[buyer];
    }

    function escrowRemaining() public view returns (uint256) {
        return escrowBalance;
    }

    function isRefunding() public view returns (bool) {
        return state == State.Refunding;
    }
}
