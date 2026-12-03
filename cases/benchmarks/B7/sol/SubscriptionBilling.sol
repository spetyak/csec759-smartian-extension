pragma solidity ^0.4.25;

/**
 * SubscriptionBilling
 *
 * A prepaid billing contract for a SaaS product. An enterprise sponsor funds a
 * credit line and the billing robot charges whichever subscribers are due,
 * five at a time. The batch size is a contract constant and the caller passes
 * no list, so the credit line can only be driven past zero over a long run of
 * calls.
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

contract SubscriptionBilling {
    using SafeMath for uint256;

    enum Plan { Basic, Team, Enterprise }

    struct Subscriber {
        Plan plan;
        uint256 enrolledAt;
        uint256 cyclesBilled;
        uint256 totalBilled;
        bool suspended;
        bool active;
    }

    string public constant serviceName = "Stratus Analytics";
    uint8 public constant decimals = 6;

    // The sponsor prepays a 60,000 USDC credit line.
    uint256 public constant SPONSOR_CREDIT = 60000 * 10 ** 6;
    // Each billed seat costs a flat 50 USDC per cycle.
    uint256 public constant SEAT_PRICE = 50 * 10 ** 6;
    // Seats charged by one call to chargeDueSubscribers.
    uint256 public constant BILLING_BATCH = 5;
    uint256 public constant GRACE_PERIOD = 14 days;

    address public billingRobot;
    address public sponsor;
    uint256 public creditLine;
    uint256 public billingCursor;
    uint256 public cycleCount;
    uint256 public invoicesIssued;
    uint256 public revenueRecognised;
    uint256 public subscriberCount;
    bool public billingPaused;

    address[] public subscriberList;
    mapping(address => Subscriber) public subscribers;
    mapping(address => uint256) public outstandingInvoice;
    mapping(uint8 => uint256) public planSeats;

    event Subscribed(address indexed account, Plan plan);
    event Unsubscribed(address indexed account);
    event Charged(address indexed account, uint256 amount, uint256 cycle);
    event CycleClosed(uint256 indexed cycle, uint256 charged, uint256 creditLeft);
    event CreditTopUp(uint256 amount, uint256 newCredit);
    event BillingPaused(bool paused);

    modifier onlyRobot() {
        require(msg.sender == billingRobot, "caller is not the billing robot");
        _;
    }

    modifier onlySponsor() {
        require(msg.sender == sponsor, "caller is not the sponsor");
        _;
    }

    constructor() public {
        billingRobot = msg.sender;
        sponsor = msg.sender;
        creditLine = SPONSOR_CREDIT;
        _subscribe(msg.sender, Plan.Enterprise);
    }

    function _subscribe(address account, Plan plan) internal {
        require(!subscribers[account].active, "already subscribed");
        subscribers[account] = Subscriber({
            plan: plan,
            enrolledAt: block.timestamp,
            cyclesBilled: 0,
            totalBilled: 0,
            suspended: false,
            active: true
        });
        subscriberList.push(account);
        subscriberCount++;
        planSeats[uint8(plan)]++;
        emit Subscribed(account, plan);
    }

    function subscribe(address account, Plan plan) public onlyRobot {
        require(account != address(0), "zero address");
        _subscribe(account, plan);
    }

    function unsubscribe(address account) public onlyRobot {
        require(subscribers[account].active, "not subscribed");
        subscribers[account].active = false;
        subscriberCount--;
        planSeats[uint8(subscribers[account].plan)]--;
        emit Unsubscribed(account);
    }

    function suspend(address account, bool state) public onlyRobot {
        require(subscribers[account].active, "not subscribed");
        subscribers[account].suspended = state;
    }

    function topUpCredit(uint256 amount) public onlySponsor {
        require(amount > 0, "amount is zero");
        creditLine = creditLine.add(amount);
        emit CreditTopUp(amount, creditLine);
    }

    function setSponsor(address newSponsor) public onlySponsor {
        require(newSponsor != address(0), "zero address");
        sponsor = newSponsor;
    }

    function pauseBilling(bool state) public onlyRobot {
        billingPaused = state;
        emit BillingPaused(state);
    }

    /**
     * Charge the next five seats on the rotating subscriber list. The invoice
     * ledger is credited with SafeMath, but the sponsor's credit line is
     * reduced by a bare subtraction, so the cycle that takes it past zero wraps
     * creditLine around to near 2**256 and billing never stops.
     */
    function chargeDueSubscribers() public onlyRobot returns (uint256) {
        require(!billingPaused, "billing is paused");
        require(subscriberList.length > 0, "no subscribers");
        for (uint256 i = 0; i < BILLING_BATCH; i++) {
            address account = subscriberList[billingCursor % subscriberList.length];
            creditLine -= SEAT_PRICE;
            outstandingInvoice[account] = outstandingInvoice[account].add(SEAT_PRICE);
            subscribers[account].totalBilled = subscribers[account].totalBilled.add(SEAT_PRICE);
            subscribers[account].cyclesBilled++;
            revenueRecognised = revenueRecognised.add(SEAT_PRICE);
            invoicesIssued++;
            billingCursor++;
            emit Charged(account, SEAT_PRICE, cycleCount);
        }
        cycleCount++;
        emit CycleClosed(cycleCount, BILLING_BATCH, creditLine);
        return creditLine;
    }

    function settleInvoice(uint256 amount) public returns (uint256) {
        require(amount > 0, "amount is zero");
        require(amount <= outstandingInvoice[msg.sender], "amount exceeds invoice");
        outstandingInvoice[msg.sender] = outstandingInvoice[msg.sender].sub(amount);
        return outstandingInvoice[msg.sender];
    }

    function cyclesRemaining() public view returns (uint256) {
        return creditLine / (SEAT_PRICE * BILLING_BATCH);
    }

    function seatsRemaining() public view returns (uint256) {
        return creditLine / SEAT_PRICE;
    }

    function listLength() public view returns (uint256) {
        return subscriberList.length;
    }

    function invoiceOf(address account) public view returns (uint256) {
        return outstandingInvoice[account];
    }

    function isActive(address account) public view returns (bool) {
        return subscribers[account].active && !subscribers[account].suspended;
    }

    function creditRemaining() public view returns (uint256) {
        return creditLine;
    }
}
