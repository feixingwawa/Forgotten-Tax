"""《遗忘税》CH05–FIN 叙事状态契约集成测试。

此测试不替代引擎内的任务测试；它是资料库的契约测试层，用来防止：
1. 新章节引用未注册状态；
2. 分支组合导致下一章节软锁；
3. 撤回/债务等关系性后果误删主线事实；
4. 历史选择自动替玩家写入终局宪章。

运行：python3 -m unittest discover -s tests -v
依赖：PyYAML（见 requirements-dev.txt）。
"""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
import itertools
import re
import unittest

import yaml


REPO = Path(__file__).resolve().parents[1]
BASE_REGISTRY = REPO / "docs/00_治理与正典/state/Global_State_Registry_Draft.yaml"
FUTURE_CONTRACTS = REPO / "docs/00_治理与正典/state/CH05_FIN_State_Contracts.yaml"
CH05_SCRIPT = REPO / "docs/01_章节剧本/遗忘税_第五章_交叉见证_剧本与交互分镜.md"
CH06_SCRIPT = REPO / "docs/01_章节剧本/遗忘税_第六章_无声审判_剧本与交互分镜.md"
CH07_BIBLE = REPO / "docs/01_章节剧本/遗忘税_第七章至终章_章节源稿与结局读取矩阵.md"
CH07_FIN_SCRIPT = REPO / "docs/01_章节剧本/遗忘税_第七章至终章_剧本与全结局收束逻辑.md"
EARLY_CONTRACTS = REPO / "docs/00_治理与正典/state/CH00_CH04_State_Contracts.yaml"
ACHIEVEMENTS = REPO / "docs/00_治理与正典/state/Achievement_Registry.yaml"
EVENT_CATALOG = REPO / "docs/00_治理与正典/state/Event_Catalog.yaml"

CORE_FACTS = {
    "CH05": {
        "FACT_GATE_WAS_OPENED",
        "FACT_TWO_BODIES_HOLD_NONINTERCHANGEABLE_EXPERIENCE",
        "FACT_SYSTEM_ERASED_A_THIRD_REFUSING_WITNESS",
        "FACT_CITY_WIDE_REFUSAL_HAS_BEGUN",
    },
    "CH06": {
        "FACT_CITY_WIDE_REFUSAL_HAS_BEGUN",
        "FACT_TOTAL_CLEARANCE_CANNOT_SOLVE_REPRESENTATION",
        "FACT_PUBLIC_TESTIMONY_REQUIRES_A_FORM_AND_A_WITHDRAWAL_RULE",
        "FACT_ZERO_SEAT_HAS_CALLED_A_CONSTITUTION_HEARING",
    },
    "CH07": {
        "FACT_CITY_REQUIRES_A_RULE_FOR_MEMORY_AND_WITHDRAWAL",
        "FACT_EVERY_PUBLIC_RULE_HAS_A_COST_BEARER",
        "FACT_LINXUN_REJECTS_PERMANENT_ZERO_SEAT_STATUS",
        "FACT_PLAYER_HAS_EXPLICITLY_CONFIRMED_THE_CONSTITUTION",
    },
}


@dataclass(frozen=True)
class ChapterOutcome:
    chapter_id: str
    core_facts: frozenset[str]
    campaign_writes: dict[str, str]
    evidence_tags: frozenset[str] = frozenset()
    event_log: tuple[str, ...] = ()


@dataclass
class Speaker:
    speaker_id: str
    category: str
    can_withdraw: bool = True
    withdrawn: bool = False


@dataclass
class StoryContractReference:
    """极小的、引擎无关的契约参考模型，仅用于覆盖状态组合。"""

    ch05_responsibility_values: set[str] = field(
        default_factory=lambda: {
            "DISTRIBUTED_DUTY",
            "SINGLE_BEARER",
            "CONDITIONAL_ROTATION",
            "OPEN_DUTY",
        }
    )
    ch05_boundary_values: set[str] = field(
        default_factory=lambda: {"SEPARATE_RECORDS", "LINKED_RECORDS", "DECLARED_BLANK"}
    )
    testimony_values: set[str] = field(
        default_factory=lambda: {
            "INDIVIDUAL_NAMES",
            "SHARED_TITLE",
            "PLAYER_PROXY",
            "OPEN_SILENCE",
        }
    )
    clearance_values: set[str] = field(
        default_factory=lambda: {
            "MORATORIUM_WITH_WITNESSES",
            "CONDITIONAL_CLEARANCE",
            "PUBLIC_REFUSAL",
            "EMERGENCY_DELEGATION",
        }
    )

    def complete_ch05(self, responsibility: str, boundary: str) -> ChapterOutcome:
        if responsibility not in self.ch05_responsibility_values:
            raise ValueError(f"Unknown CH05 responsibility: {responsibility}")
        if boundary not in self.ch05_boundary_values:
            raise ValueError(f"Unknown CH05 boundary: {boundary}")

        evidence = {
            "DISTRIBUTED_DUTY": "COLLECTIVE_RESPONSIBILITY_VISIBLE",
            "SINGLE_BEARER": "RESPONSIBILITY_REQUIRES_A_BEARER",
            "CONDITIONAL_ROTATION": "CONSENT_CAN_BE_WITHDRAWN",
            "OPEN_DUTY": "UNFINISHED_IDENTITY_MAY_REMAIN_UNNAMED",
        }[responsibility]
        return ChapterOutcome(
            chapter_id="CH05",
            core_facts=frozenset(CORE_FACTS["CH05"]),
            campaign_writes={
                "chapter.ch05.cross_witness_result": responsibility,
                "chapter.ch05.record_boundary": boundary,
            },
            evidence_tags=frozenset({evidence}),
        )

    def resolve_ch06_speakers(
        self,
        ch05: ChapterOutcome,
        return_policy: str = "LIMITED_COHABITATION",
        record_custodian: str = "LUOFEI",
        supported_petitioner: str = "XU_DENG",
    ) -> list[Speaker]:
        assert ch05.chapter_id == "CH05"
        assert "chapter.ch05.cross_witness_result" in ch05.campaign_writes
        assert "chapter.ch05.record_boundary" in ch05.campaign_writes

        private_id = {"LUOFEI": "luofei", "CENYAO": "cenyao", "SHENG_LU": "zhouyan"}.get(
            record_custodian, "luofei"
        )
        returning_id = {
            "XU_DENG": "xudeng",
            "ZHOU_CEN": "zhoucen",
            "SUBJECT_SEVENTEEN": "subject17",
        }.get(supported_petitioner, "cendian")
        if return_policy == "SEALED_ARCHIVE":
            returning_id = f"archive_{returning_id}"
        return [
            Speaker(private_id, "private"),
            Speaker("shenglu", "labor"),
            Speaker(returning_id, "returning"),
        ]

    def apply_withdrawal(self, speakers: list[Speaker], category: str) -> list[Speaker]:
        """撤回不造成软锁：以现场/卷宗备选人保留同类事实。"""
        found = False
        for speaker in speakers:
            if speaker.category == category:
                speaker.withdrawn = True
                found = True
                break
        if not found:
            raise ValueError(f"No {category} speaker to withdraw")
        fallback = {
            "private": Speaker("dossier_relation_witness", "private", can_withdraw=False),
            "labor": Speaker("kitchen_shift_log", "labor", can_withdraw=False),
            "returning": Speaker("anchor_object_witness", "returning", can_withdraw=False),
        }[category]
        return [speaker for speaker in speakers if not speaker.withdrawn] + [fallback]

    def complete_ch06(
        self,
        speakers: list[Speaker],
        testimony_mode: str,
        clearance_response: str,
        memory_debts: tuple[str, ...] = (),
    ) -> ChapterOutcome:
        if testimony_mode not in self.testimony_values:
            raise ValueError(f"Unknown testimony mode: {testimony_mode}")
        if clearance_response not in self.clearance_values:
            raise ValueError(f"Unknown clearance response: {clearance_response}")
        categories = {speaker.category for speaker in speakers}
        if categories != {"private", "labor", "returning"}:
            raise ValueError("CH06 requires exactly one available speaker category for private/labor/returning")

        evidence = {
            "INDIVIDUAL_NAMES": "PERSONAL_MEMORY_INVIOLABLE",
            "SHARED_TITLE": "PUBLIC_WITNESS_REQUIRES_BOUNDARY",
            "PLAYER_PROXY": "REPRESENTATION_REQUIRES_ACCOUNTABILITY",
            "OPEN_SILENCE": "UNFINISHED_IDENTITY_MAY_REMAIN_UNNAMED",
        }[testimony_mode]
        events = [f"PublicTestimony.{testimony_mode}", f"Clearance.{clearance_response}"]
        if testimony_mode == "PLAYER_PROXY":
            events.append("Representation.AccountabilityLogged")
        if testimony_mode == "OPEN_SILENCE":
            events.append("BlankSeat.Declared")
        for debt in memory_debts:
            events.append(f"PresentationDebt.{debt}")

        return ChapterOutcome(
            chapter_id="CH06",
            core_facts=frozenset(CORE_FACTS["CH06"]),
            campaign_writes={
                "chapter.ch06.public_testimony_mode": testimony_mode,
                "chapter.ch06.clearance_response": clearance_response,
            },
            evidence_tags=frozenset({evidence}),
            event_log=tuple(events),
        )

    def chapter7_clause_options(self, evidence_tags: set[str]) -> dict[str, set[str]]:
        """历史论据扩展条款表达，但每轴保留至少两个基础选择。"""
        options = {
            "private_memory": {"NO_EXPROPRIATION", "DECLARED_BLANK"},
            "withdrawal_right": {"IMMEDIATE_WITHDRAWAL", "TIME_LIMITED_WITHDRAWAL"},
            "public_safety_limit": {"MINIMUM_RESTRAINT", "NEVER_ERASE_TESTIMONY"},
            "victim_priority": {"DIRECTLY_AFFECTED_FIRST", "SAFE_SILENCE_FIRST"},
            "collective_responsibility": {"VISIBLE_DISTRIBUTION", "DECLARED_VACANCY"},
            "identity_cohabitation": {"PRIVATE_CASE_LICENSE", "NO_FORCED_CLASSIFICATION"},
            "representation_right": {"NO_PROXY_SPEECH", "ACCOUNTABLE_EMERGENCY_PROXY"},
            "tax_burden": {"HISTORICAL_REPAIR", "TRANSPARENT_DEFICIT"},
            "uncertainty_tolerance": {"FRAGILE_COEXISTENCE", "REFUSE_FALSE_FINALITY"},
        }
        if "CONSENT_CAN_BE_WITHDRAWN" in evidence_tags:
            options["withdrawal_right"].add("TRACE_PRESERVING_WITHDRAWAL")
            options["identity_cohabitation"].add("REVOCABLE_REGISTERED_AGREEMENT")
        if "COLLECTIVE_RESPONSIBILITY_VISIBLE" in evidence_tags:
            options["collective_responsibility"].add("VISIBLE_DISTRIBUTION")
            options["representation_right"].add("JOINT_REPRESENTATION")
        if "RESPONSIBILITY_REQUIRES_A_BEARER" in evidence_tags:
            options["collective_responsibility"].add("EMERGENCY_SINGLE_BEARER")
        if "UNFINISHED_IDENTITY_MAY_REMAIN_UNNAMED" in evidence_tags:
            options["uncertainty_tolerance"].add("REFUSE_FALSE_FINALITY")
            options["private_memory"].add("DECLARED_BLANK")
        if "REPRESENTATION_REQUIRES_ACCOUNTABILITY" in evidence_tags:
            options["representation_right"].add("ACCOUNTABLE_EMERGENCY_PROXY")
        return options

    def resolve_fin(
        self,
        axes: dict[str, str],
        linxun_mode: str,
        memory_debts: tuple[str, ...] = (),
    ) -> dict[str, str | tuple[str, ...]]:
        if any(value is None for value in axes.values()) or len(axes) != 9:
            raise ValueError("FIN requires all nine explicitly confirmed constitution axes")
        if linxun_mode not in {"WITNESS", "SIBLING_MEMORY", "DECLARED_BLANK", "WITHDRAWN_TRACE"}:
            raise ValueError("FIN requires a valid Linxun relation mode")

        if axes["private_memory"] == "DECLARED_BLANK" and axes["uncertainty_tolerance"] == "REFUSE_FALSE_FINALITY":
            city_spine = "DECLARED_BLANK"
        elif axes["collective_responsibility"] in {"VISIBLE_DISTRIBUTION", "REVOCABLE_ROTATION"}:
            city_spine = "WITNESS_CITY"
        elif axes["uncertainty_tolerance"] in {"FRAGILE_COEXISTENCE", "TIME_BOUND_NEGOTIATION"}:
            city_spine = "FRAGILE_COEXISTENCE"
        elif axes["collective_responsibility"] == "EMERGENCY_SINGLE_BEARER":
            city_spine = "QUIET_BREAKWATER"
        else:
            city_spine = "UNOWNED_TIDE"
        return {
            "city_spine": city_spine,
            "linxun_mode": linxun_mode,
            "presentation_debts": memory_debts,
        }


class StoryContractIntegrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        with BASE_REGISTRY.open(encoding="utf-8") as handle:
            cls.base = yaml.safe_load(handle)
        with FUTURE_CONTRACTS.open(encoding="utf-8") as handle:
            cls.future = yaml.safe_load(handle)
        with EARLY_CONTRACTS.open(encoding="utf-8") as handle:
            cls.early = yaml.safe_load(handle)
        with ACHIEVEMENTS.open(encoding="utf-8") as handle:
            cls.achievements = yaml.safe_load(handle)
        with EVENT_CATALOG.open(encoding="utf-8") as handle:
            cls.events = yaml.safe_load(handle)
        cls.model = StoryContractReference()

    def test_contract_documents_and_chapter_scripts_exist(self) -> None:
        for path in [
            BASE_REGISTRY, EARLY_CONTRACTS, FUTURE_CONTRACTS, ACHIEVEMENTS, EVENT_CATALOG,
            CH05_SCRIPT, CH06_SCRIPT, CH07_BIBLE, CH07_FIN_SCRIPT,
        ]:
            self.assertTrue(path.exists(), f"Missing required design artifact: {path}")

    def test_future_contract_states_close_the_ch06_registry_gap(self) -> None:
        base_states = {state["state_id"] for state in self.base["states"]}
        future_states = {state["state_id"] for state in self.future["states"]}
        all_states = base_states | future_states
        for state_id in {
            "chapter.ch05.cross_witness_result",
            "chapter.ch05.record_boundary",
            "chapter.ch06.public_testimony_mode",
            "chapter.ch06.clearance_response",
            "chapter.ch07.linxun_relation_mode",
            "constitution.axes",
        }:
            self.assertIn(state_id, all_states)

        base_text = BASE_REGISTRY.read_text(encoding="utf-8")
        references = set(re.findall(r"chapter\.ch0[0-9]\.[a-z0-9_.]+", base_text))
        undeclared = references - all_states
        self.assertEqual(undeclared, set(), f"Undeclared chapter state references: {sorted(undeclared)}")

    def test_ch05_all_responsibility_boundary_combinations_reach_ch06(self) -> None:
        for responsibility, boundary in itertools.product(
            self.model.ch05_responsibility_values, self.model.ch05_boundary_values
        ):
            with self.subTest(responsibility=responsibility, boundary=boundary):
                outcome = self.model.complete_ch05(responsibility, boundary)
                self.assertEqual(outcome.core_facts, CORE_FACTS["CH05"])
                self.assertEqual(outcome.campaign_writes["chapter.ch05.cross_witness_result"], responsibility)
                self.assertEqual(outcome.campaign_writes["chapter.ch05.record_boundary"], boundary)
                speakers = self.model.resolve_ch06_speakers(outcome)
                self.assertEqual({speaker.category for speaker in speakers}, {"private", "labor", "returning"})

    def test_ch06_withdrawal_has_fact_equivalent_fallback(self) -> None:
        outcome = self.model.complete_ch05("OPEN_DUTY", "DECLARED_BLANK")
        for withdrawn_category in ["private", "labor", "returning"]:
            with self.subTest(withdrawn_category=withdrawn_category):
                speakers = self.model.resolve_ch06_speakers(outcome, return_policy="SEALED_ARCHIVE")
                recovered = self.model.apply_withdrawal(speakers, withdrawn_category)
                self.assertEqual({speaker.category for speaker in recovered}, {"private", "labor", "returning"})
                ch06 = self.model.complete_ch06(recovered, "OPEN_SILENCE", "PUBLIC_REFUSAL")
                self.assertEqual(ch06.core_facts, CORE_FACTS["CH06"])

    def test_all_ch06_testimony_clearance_combinations_reach_ch07(self) -> None:
        ch05 = self.model.complete_ch05("DISTRIBUTED_DUTY", "LINKED_RECORDS")
        speakers = self.model.resolve_ch06_speakers(ch05)
        for testimony, clearance in itertools.product(self.model.testimony_values, self.model.clearance_values):
            with self.subTest(testimony=testimony, clearance=clearance):
                outcome = self.model.complete_ch06(speakers, testimony, clearance)
                self.assertEqual(outcome.core_facts, CORE_FACTS["CH06"])
                self.assertEqual(outcome.campaign_writes["chapter.ch06.public_testimony_mode"], testimony)
                self.assertEqual(outcome.campaign_writes["chapter.ch06.clearance_response"], clearance)
                options = self.model.chapter7_clause_options(set(outcome.evidence_tags))
                self.assertEqual(set(options), {
                    "private_memory", "withdrawal_right", "public_safety_limit", "victim_priority",
                    "collective_responsibility", "identity_cohabitation", "representation_right",
                    "tax_burden", "uncertainty_tolerance",
                })
                self.assertTrue(all(len(choices) >= 2 for choices in options.values()))

    def test_proxy_and_silence_modes_create_required_audit_events(self) -> None:
        ch05 = self.model.complete_ch05("SINGLE_BEARER", "SEPARATE_RECORDS")
        speakers = self.model.resolve_ch06_speakers(ch05)
        proxy = self.model.complete_ch06(speakers, "PLAYER_PROXY", "EMERGENCY_DELEGATION")
        silence = self.model.complete_ch06(speakers, "OPEN_SILENCE", "PUBLIC_REFUSAL")
        self.assertIn("Representation.AccountabilityLogged", proxy.event_log)
        self.assertIn("BlankSeat.Declared", silence.event_log)

    def test_memory_debts_change_presentation_not_endgame_access(self) -> None:
        ch05 = self.model.complete_ch05("CONDITIONAL_ROTATION", "LINKED_RECORDS")
        speakers = self.model.resolve_ch06_speakers(ch05)
        normal = self.model.complete_ch06(speakers, "SHARED_TITLE", "MORATORIUM_WITH_WITNESSES")
        debt = self.model.complete_ch06(
            speakers,
            "SHARED_TITLE",
            "MORATORIUM_WITH_WITNESSES",
            memory_debts=("NAMELESS", "WHITE_FIRE"),
        )
        self.assertEqual(normal.core_facts, debt.core_facts)
        self.assertEqual(normal.campaign_writes, debt.campaign_writes)
        self.assertIn("PresentationDebt.NAMELESS", debt.event_log)
        self.assertIn("PresentationDebt.WHITE_FIRE", debt.event_log)

    def test_evidence_tags_do_not_autofill_constitution_axes(self) -> None:
        all_evidence = {
            "CONSENT_CAN_BE_WITHDRAWN",
            "COLLECTIVE_RESPONSIBILITY_VISIBLE",
            "RESPONSIBILITY_REQUIRES_A_BEARER",
            "UNFINISHED_IDENTITY_MAY_REMAIN_UNNAMED",
            "REPRESENTATION_REQUIRES_ACCOUNTABILITY",
        }
        options = self.model.chapter7_clause_options(all_evidence)
        self.assertTrue(all(len(choices) >= 2 for choices in options.values()))
        axes = {axis: sorted(choices)[0] for axis, choices in options.items()}
        self.assertEqual(len(axes), 9)
        self.assertNotIn(None, axes.values())

    def test_fin_requires_explicit_nine_axes_and_valid_linxun_mode(self) -> None:
        options = self.model.chapter7_clause_options({"CONSENT_CAN_BE_WITHDRAWN"})
        valid_axes = {axis: sorted(choices)[0] for axis, choices in options.items()}
        ending = self.model.resolve_fin(valid_axes, "WITHDRAWN_TRACE", memory_debts=("NAMELESS",))
        self.assertIn(ending["city_spine"], {
            "WITNESS_CITY", "FRAGILE_COEXISTENCE", "QUIET_BREAKWATER", "UNOWNED_TIDE", "DECLARED_BLANK"
        })
        with self.assertRaises(ValueError):
            self.model.resolve_fin({"private_memory": "NO_EXPROPRIATION"}, "WITNESS")
        with self.assertRaises(ValueError):
            self.model.resolve_fin(valid_axes, "PERMANENT_ZERO_SEAT")

    def test_scripts_expose_all_contract_branches_and_automation_markers(self) -> None:
        ch05 = CH05_SCRIPT.read_text(encoding="utf-8")
        ch06 = CH06_SCRIPT.read_text(encoding="utf-8")
        ch07 = CH07_BIBLE.read_text(encoding="utf-8")
        for marker in self.model.ch05_responsibility_values | self.model.ch05_boundary_values:
            self.assertIn(marker, ch05)
        for marker in self.model.testimony_values | self.model.clearance_values:
            self.assertIn(marker, ch06)
        for marker in ["constitution.axes", "最后一次征税", "空白家书"]:
            self.assertIn(marker, ch07)

    def test_ch06_canonical_name_distinguishes_chapter_and_event(self) -> None:
        ch05 = CH05_SCRIPT.read_text(encoding="utf-8")
        ch06 = CH06_SCRIPT.read_text(encoding="utf-8")
        canonical = (REPO / "docs/00_治理与正典/governance/Canon_R1_正典治理方案.md").read_text(encoding="utf-8")
        self.assertIn("第六章《无声审判》", ch06)
        self.assertIn("副标题/事件名**：全港拒缴日", ch06)
        self.assertIn("CH06《无声审判》", ch05)
        self.assertNotIn("CH06《全港拒缴日》", ch05)
        self.assertIn("| CH06 | 无声审判（全港拒缴日事件）", canonical)

    def test_early_contracts_close_ch00_to_ch04_outcome_gaps(self) -> None:
        declared_states = {
            state["state_id"]
            for registry in (self.base, self.early, self.future)
            for state in registry["states"]
        }
        contracts = self.early["outcome_contracts"]
        for chapter in ["CH00", "CH01", "CH02", "CH03", "CH04"]:
            with self.subTest(chapter=chapter):
                self.assertIn(chapter, contracts)
                contract = contracts[chapter]
                self.assertTrue(contract["guarantees"])
                self.assertTrue(contract["writes"])
                self.assertTrue(contract["consumers"])
                self.assertTrue(contract["fallback"])
                for state_id in contract["writes"]:
                    self.assertIn(state_id, declared_states, f"{chapter} writes undeclared state {state_id}")
                for state_id in contract["inputs"]["required"]:
                    self.assertIn(state_id, declared_states, f"{chapter} reads undeclared state {state_id}")

    def test_all_state_contracts_have_a_usable_consumer_or_presentation_role(self) -> None:
        contracts = {**self.early["outcome_contracts"], **self.future["outcome_contracts"]}
        cross_chapter_reads = {
            state_id
            for contract in contracts.values()
            for group in ("required", "optional")
            for state_id in contract.get("inputs", {}).get(group, [])
        }
        terminal_or_profile_states = {
            "progress.completed_chapters",
            "ending.first_case_resolution",
            "ending.city_spine",
            "ending.epilogue_profile",
        }
        for chapter, contract in contracts.items():
            with self.subTest(chapter=chapter):
                writes = set(contract.get("writes", []))
                locally_declared_consumers = set(contract.get("consumers", {}))
                for state_id in writes:
                    self.assertTrue(
                        state_id in locally_declared_consumers
                        or state_id in cross_chapter_reads
                        or state_id in terminal_or_profile_states,
                        f"{chapter} writes {state_id} without a declared downstream consumer",
                    )

    def test_achievement_registry_has_stable_events_and_declared_states(self) -> None:
        declared_states = {
            state["state_id"]
            for registry in (self.base, self.early, self.future)
            for state in registry["states"]
        }
        declared_events = {
            event["id"]
            for chapter in self.events["chapters"].values()
            for event in chapter["events"]
        }
        required_sets = set(self.achievements["quality_gates"]["required_chapter_sets"])
        self.assertEqual(required_sets, set(self.achievements["achievement_sets"]))
        forbidden = set(self.achievements["quality_gates"]["forbidden_trigger_tokens"])

        def walk(value):
            if isinstance(value, dict):
                yield value
                for child in value.values():
                    yield from walk(child)
            elif isinstance(value, list):
                for child in value:
                    yield from walk(child)

        all_ids = set()
        for chapter_set, payload in self.achievements["achievement_sets"].items():
            categories = set()
            self.assertTrue(payload["entries"], f"{chapter_set} has no achievements")
            for achievement in payload["entries"]:
                with self.subTest(chapter_set=chapter_set, achievement=achievement["id"]):
                    self.assertNotIn(achievement["id"], all_ids)
                    all_ids.add(achievement["id"])
                    self.assertTrue(achievement["non_blocking"])
                    self.assertTrue(achievement["anti_exploit"])
                    self.assertTrue(achievement["description_zh"])
                    categories.add(achievement["category"])
                    for node in walk(achievement["trigger"]):
                        if "event" in node:
                            self.assertIn(node["event"], declared_events)
                        if "equals" in node:
                            self.assertIn(node["equals"]["state"], declared_states)
                        if "count_at_least" in node:
                            source = node["count_at_least"]["source"]
                            self.assertIn(f"constitution.{source}" if not source.startswith("constitution.") else source, declared_states)
                    trigger_text = str(achievement["trigger"])
                    self.assertTrue(all(token not in trigger_text for token in forbidden))
            if chapter_set != "CH07_FIN_EP":
                self.assertTrue(categories & {"story", "discovery"}, f"{chapter_set} lacks story/discovery achievement")
                self.assertTrue(categories & {"boundary", "choice", "exploration"}, f"{chapter_set} lacks boundary/choice achievement")

    def test_event_catalog_covers_all_contract_and_achievement_events(self) -> None:
        event_ids = {
            event["id"]
            for chapter in self.events["chapters"].values()
            for event in chapter["events"]
        }
        achievement_events = set(re.findall(r"event['\\\"]?:?\\s*['\\\"]([A-Za-z0-9.]+)", str(self.achievements)))
        self.assertTrue(achievement_events <= event_ids, sorted(achievement_events - event_ids))
        for required in [
            "Chapter05.CrossWitnessConfirmed",
            "Chapter06.PublicTestimonyConfirmed",
            "Chapter06.ClearanceResponseConfirmed",
            "Chapter07.ConstitutionFinalized",
            "Ending.FirstCaseResolved",
            "Epilogue.Completed",
        ]:
            self.assertIn(required, event_ids)

    def test_ch07_fin_script_requires_explicit_axes_and_no_permanent_linxun_seat(self) -> None:
        script = CH07_FIN_SCRIPT.read_text(encoding="utf-8")
        for marker in [
            "归航宪章", "最后一次征税", "空白家书", "constitution.axes",
            "chapter.ch07.linxun_relation_mode", "九条宪章", "闻霁",
            "也没有一个结局能让林珣继续永久承担零号席位",
        ]:
            self.assertIn(marker, script)
        self.assertNotIn("永久零号席位结局", script)

    def test_future_contracts_have_outcome_contracts_and_fallbacks(self) -> None:
        contracts = self.future["outcome_contracts"]
        for chapter in ["CH05", "CH06", "CH07", "FIN"]:
            with self.subTest(chapter=chapter):
                self.assertIn(chapter, contracts)
                self.assertTrue(contracts[chapter]["guarantees"])
                self.assertTrue(contracts[chapter]["fallback"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
