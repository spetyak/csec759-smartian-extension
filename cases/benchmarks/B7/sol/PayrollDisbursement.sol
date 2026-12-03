pragma solidity ^0.4.25;

/**
 * PayrollDisbursement
 *
 * A stablecoin payroll contract (6 decimals, USDC conventions). The operator
 * submits a list of employees per pay run, but the contract caps the list at
 * MAX_BATCH entries, so exhausting the payroll budget needs both a reasonably
 * long list and a number of separate runs.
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

contract PayrollDisbursement is Ownable {
    using SafeMath for uint256;

    struct Employee {
        bytes32 department;
        uint256 hiredAt;
        uint256 paidToDate;
        uint256 runsPaid;
        bool active;
    }

    string public constant name = "Northwind Payroll";
    uint8 public constant decimals = 6;

    // 1,200,000 USDC funds the payroll account at deployment.
    uint256 public constant INITIAL_BUDGET = 1200000 * 10 ** 6;
    // Every employee on a run is paid a flat 4,000 USDC.
    uint256 public constant STANDARD_SALARY = 4000 * 10 ** 6;
    // A single pay run may not exceed 25 employees.
    uint256 public constant MAX_BATCH = 25;

    uint256 public payrollBudget;
    uint256 public payRunCount;
    uint256 public totalDisbursed;
    uint256 public headcount;
    address public financeController;
    bool public frozen;

    mapping(address => Employee) public employees;
    mapping(address => uint256) public netPaid;
    mapping(bytes32 => uint256) public departmentSpend;

    event EmployeeAdded(address indexed account, bytes32 department);
    event EmployeeRemoved(address indexed account);
    event SalaryPaid(address indexed account, uint256 amount, uint256 run);
    event PayRunCompleted(uint256 indexed run, uint256 count, uint256 remaining);
    event BudgetIncreased(uint256 amount, uint256 newBudget);
    event PayrollFrozen(bool frozen);

    modifier notFrozen() {
        require(!frozen, "payroll is frozen");
        _;
    }

    modifier onlyFinance() {
        require(msg.sender == owner || msg.sender == financeController, "not authorised");
        _;
    }

    constructor() public {
        payrollBudget = INITIAL_BUDGET;
        financeController = msg.sender;
    }

    function addEmployee(address account, bytes32 department) public onlyOwner {
        require(account != address(0), "zero address");
        require(!employees[account].active, "already employed");
        employees[account] = Employee({
            department: department,
            hiredAt: block.timestamp,
            paidToDate: 0,
            runsPaid: 0,
            active: true
        });
        headcount++;
        emit EmployeeAdded(account, department);
    }

    function removeEmployee(address account) public onlyOwner {
        require(employees[account].active, "not employed");
        employees[account].active = false;
        headcount--;
        emit EmployeeRemoved(account);
    }

    function setFinanceController(address controller) public onlyOwner {
        require(controller != address(0), "zero address");
        financeController = controller;
    }

    function increaseBudget(uint256 amount) public onlyOwner {
        require(amount > 0, "amount is zero");
        payrollBudget = payrollBudget.add(amount);
        emit BudgetIncreased(amount, payrollBudget);
    }

    function freeze(bool state) public onlyOwner {
        frozen = state;
        emit PayrollFrozen(state);
    }

    /**
     * Run payroll for a batch of employees. Each employee's ledger entry is
     * added with SafeMath, but the budget is reduced by a bare subtraction, so
     * the run that takes the budget past zero wraps payrollBudget around to
     * near 2**256 instead of reverting.
     */
    function payCycle(address[] staff) public onlyFinance notFrozen returns (uint256) {
        require(staff.length > 0, "empty batch");
        require(staff.length <= MAX_BATCH, "batch exceeds MAX_BATCH");
        for (uint256 i = 0; i < staff.length; i++) {
            address account = staff[i];
            payrollBudget -= STANDARD_SALARY;
            netPaid[account] = netPaid[account].add(STANDARD_SALARY);
            employees[account].paidToDate = employees[account].paidToDate.add(STANDARD_SALARY);
            employees[account].runsPaid++;
            departmentSpend[employees[account].department] += STANDARD_SALARY;
            totalDisbursed = totalDisbursed.add(STANDARD_SALARY);
            emit SalaryPaid(account, STANDARD_SALARY, payRunCount);
        }
        payRunCount++;
        emit PayRunCompleted(payRunCount, staff.length, payrollBudget);
        return payrollBudget;
    }

    function payOne(address account) public onlyFinance notFrozen returns (bool) {
        require(employees[account].active, "not employed");
        require(payrollBudget >= STANDARD_SALARY, "budget exhausted");
        payrollBudget = payrollBudget.sub(STANDARD_SALARY);
        netPaid[account] = netPaid[account].add(STANDARD_SALARY);
        employees[account].paidToDate = employees[account].paidToDate.add(STANDARD_SALARY);
        employees[account].runsPaid++;
        totalDisbursed = totalDisbursed.add(STANDARD_SALARY);
        emit SalaryPaid(account, STANDARD_SALARY, payRunCount);
        return true;
    }

    function runsRemaining() public view returns (uint256) {
        return payrollBudget / (STANDARD_SALARY * MAX_BATCH);
    }

    function salariesRemaining() public view returns (uint256) {
        return payrollBudget / STANDARD_SALARY;
    }

    function isEmployed(address account) public view returns (bool) {
        return employees[account].active;
    }

    function paidToDate(address account) public view returns (uint256) {
        return employees[account].paidToDate;
    }

    function budget() public view returns (uint256) {
        return payrollBudget;
    }
}
