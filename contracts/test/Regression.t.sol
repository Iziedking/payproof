// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {Listings} from "../src/Listings.sol";
import {RuleRegistry} from "../src/RuleRegistry.sol";
import {SplitVault} from "../src/SplitVault.sol";
import {ShareToken} from "../src/ShareToken.sol";
import {CircuitRef} from "../src/Circuits.sol";
import {MockCircuits, MockToken} from "./MockCircuits.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// The three findings of the outside read (2026-11-27), written so the file compiles against the
/// contracts before and after the fix: it uses only names both versions have and a bare
/// expectRevert. Each test passes on the fixed contracts and fails on the deployed P4 contracts
/// (scripts/p6/contracts-test.sh runs it against both and records the result).
contract RegressionTest is Test {
    address lister = makeAddr("lister");
    address hunter = makeAddr("hunter");
    address op = makeAddr("operator");
    address buyer = makeAddr("buyer");
    address treasury = makeAddr("treasury");

    MockCircuits cpu;
    RuleRegistry reg;
    Listings lst;
    MockToken usd;

    function setUp() public {
        vm.roll(1000);
        vm.warp(1_800_000_000);
        cpu = new MockCircuits();
        cpu.set(9, MockCircuits.Kind.CnRule, 32, 64, hex"0000000200000309");
        cpu.set(16, MockCircuits.Kind.CnEngineB, 32, 64, hex"0000000200000310");
        cpu.set(40, MockCircuits.Kind.AlwaysValid, 32, 1, hex"0000000100000340");
        reg = new RuleRegistry();
        lst = new Listings(reg, treasury, address(this));
        usd = new MockToken(6, 0);
        usd.mint(lister, 10e6);
        vm.prank(lister);
        usd.approve(address(lst), type(uint256).max);
    }

    function bonus17() internal pure returns (bytes memory) {
        return hex"11000000";
    }

    /// Finding 1: a withdraw request must lapse. Old code: a request made on day one is still
    /// usable 10 days and 1 second later, so the withdraw succeeds and this test fails.
    function test_regression_withdrawRequestLapses() public {
        uint256 rule = reg.registerRule(CircuitRef(address(cpu), 9), CircuitRef(address(0), 0), 64, "cn");
        vm.prank(lister);
        uint256 id = lst.list(rule, CircuitRef(address(cpu), 16), IERC20(address(usd)), 1e6);
        vm.prank(lister);
        lst.requestWithdraw(id);
        vm.warp(block.timestamp + 7 days + 3 days + 1);
        vm.expectRevert();
        vm.prank(lister);
        lst.withdraw(id);
    }

    /// Finding 2: only the operator opens rounds, so nobody else can time the carry. Old code:
    /// a buyer opens a 1-unit round that pulls in the whole carry, and this test fails.
    function test_regression_onlyTheOperatorOpensRounds() public {
        cpu.set(8, MockCircuits.Kind.SplitCheck, 128, 1, hex"0000010200000308");
        cpu.set(20, MockCircuits.Kind.Fee10, 32, 32, hex"0000010200000320");
        for (uint64 i = 3; i <= 7; i++) cpu.set(i, MockCircuits.Kind.None, 32, 32, abi.encodePacked(bytes7(0), i));
        uint256 rule = reg.registerRule(CircuitRef(address(cpu), 8), CircuitRef(address(0), 0), 1, "split-v1");
        SplitVault vault = new SplitVault(reg, treasury);
        address[] memory h = new address[](2);
        (h[0], h[1]) = (op, buyer);
        uint256[] memory v = new uint256[](2);
        (v[0], v[1]) = (90, 10);
        ShareToken shares = new ShareToken("t", "T", h, v);
        MockToken pay = new MockToken(18, 0);
        pay.mint(op, 1e24);
        pay.mint(buyer, 1e24);
        vm.prank(op);
        pay.approve(address(vault), type(uint256).max);
        vm.prank(buyer);
        pay.approve(address(vault), type(uint256).max);
        CircuitRef[] memory refs = new CircuitRef[](5);
        for (uint64 i = 0; i < 5; i++) refs[i] = CircuitRef(address(cpu), 3 + i);
        vm.prank(op);
        uint256 splitId = vault.createSplit(rule, CircuitRef(address(cpu), 20), refs, address(shares), address(pay), 1 days);
        vm.roll(block.number + 1);
        vm.prank(op);
        uint256 r = vault.openRound(splitId, 10_000);
        vm.warp(block.timestamp + 1 days + 1);
        vault.rollOver(splitId, r);
        vm.roll(block.number + 1);
        vm.expectRevert();
        vm.prank(buyer);
        vault.openRound(splitId, 1);
    }

    /// Finding 3: the reveal must check the validity circuit's pinned netlist hash. Old code: a
    /// changed validity circuit is run as is, the reveal pays, and this test fails.
    function test_regression_revealChecksTheValidityHash() public {
        uint256 rule = reg.registerRule(CircuitRef(address(cpu), 9), CircuitRef(address(cpu), 40), 64, "cn-valid");
        vm.prank(lister);
        uint256 id = lst.list(rule, CircuitRef(address(cpu), 16), IERC20(address(usd)), 1e6);
        cpu.setNetlist(40, hex"02");
        bytes32 salt = keccak256("r");
        vm.prank(hunter);
        lst.commit(lst.commitmentOf(id, bonus17(), salt, hunter));
        vm.roll(block.number + 1);
        vm.expectRevert();
        vm.prank(hunter);
        lst.reveal(id, bonus17(), salt);
    }
}
