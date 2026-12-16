"""Helm template rendering tests for opt-in per-component ingress NetworkPolicies."""

from __future__ import annotations

import shutil
import subprocess
from pathlib import Path
from typing import Any

import pytest
import yaml

REPO_CHART_DIR = Path(__file__).resolve().parents[1] / "charts" / "ulakrss"

pytestmark = pytest.mark.skipif(
    shutil.which("helm") is None,
    reason="helm CLI is required for Helm template rendering tests",
)


def _prepare_offline_chart(tmp_path: Path) -> Path:
    chart_copy = tmp_path / "ulakrss"
    shutil.copytree(REPO_CHART_DIR, chart_copy)
    chart_yaml_path = chart_copy / "Chart.yaml"
    chart_meta = yaml.safe_load(chart_yaml_path.read_text(encoding="utf-8"))
    chart_meta.pop("dependencies", None)
    chart_yaml_path.write_text(yaml.safe_dump(chart_meta, sort_keys=False), encoding="utf-8")
    return chart_copy


def _render_network_policies(
    tmp_path: Path,
    values: dict[str, Any],
    *,
    release_name: str = "ulakrss",
) -> dict[str, dict[str, Any]]:
    chart_dir = _prepare_offline_chart(tmp_path)
    values_file = tmp_path / "values-test.yaml"
    values_file.write_text(yaml.safe_dump(values, sort_keys=False), encoding="utf-8")

    proc = subprocess.run(
        [
            "helm",
            "template",
            release_name,
            str(chart_dir),
            "-f",
            str(values_file),
        ],
        check=True,
        capture_output=True,
        text=True,
    )
    docs = [
        d
        for d in yaml.safe_load_all(proc.stdout)
        if isinstance(d, dict) and d.get("kind") == "NetworkPolicy"
    ]
    return {doc["metadata"]["name"]: doc for doc in docs}


def test_ingress_network_policies_off_by_default(tmp_path: Path) -> None:
    policies = _render_network_policies(tmp_path, {})
    assert policies == {}


def test_web_and_api_traefik_peer_same_entry_and_container_ports(tmp_path: Path) -> None:
    policies = _render_network_policies(
        tmp_path,
        {
            "ingress": {"enabled": True},
            "apiIngress": {"enabled": False},
            "mcp": {"enabled": False},
            "networkPolicy": {
                "ingress": {
                    "enabled": True,
                    "controllerPeers": [
                        {
                            "namespaceSelector": {
                                "matchLabels": {"kubernetes.io/metadata.name": "kube-system"}
                            },
                            "podSelector": {"matchLabels": {"app.kubernetes.io/name": "traefik"}},
                        }
                    ],
                }
            },
        },
    )

    assert set(policies.keys()) == {"ulakrss-web-ingress", "ulakrss-api-ingress"}

    web_np = policies["ulakrss-web-ingress"]
    assert web_np["spec"]["podSelector"]["matchLabels"]["app.kubernetes.io/component"] == "web"
    assert web_np["spec"]["policyTypes"] == ["Ingress"]
    assert len(web_np["spec"]["ingress"]) == 1
    web_rule = web_np["spec"]["ingress"][0]
    assert web_rule["ports"] == [{"protocol": "TCP", "port": 8080}]
    # Both namespaceSelector and podSelector MUST be in the same peer dict (AND semantics).
    assert len(web_rule["from"]) == 1
    assert "namespaceSelector" in web_rule["from"][0]
    assert "podSelector" in web_rule["from"][0]

    api_np = policies["ulakrss-api-ingress"]
    assert api_np["spec"]["podSelector"]["matchLabels"]["app.kubernetes.io/component"] == "api"
    assert api_np["spec"]["ingress"] == []


def test_mcp_enabled_explicitly_allows_mcp_to_api_only(tmp_path: Path) -> None:
    policies = _render_network_policies(
        tmp_path,
        {
            "ingress": {"enabled": True},
            "apiIngress": {"enabled": False},
            "mcp": {"enabled": True, "ingress": {"enabled": False}},
            "networkPolicy": {
                "ingress": {
                    "enabled": True,
                    "controllerPeers": [
                        {
                            "namespaceSelector": {
                                "matchLabels": {"kubernetes.io/metadata.name": "kube-system"}
                            },
                            "podSelector": {"matchLabels": {"app.kubernetes.io/name": "traefik"}},
                        }
                    ],
                    "mcp": {
                        "extraFrom": [
                            {
                                "namespaceSelector": {
                                    "matchLabels": {"kubernetes.io/metadata.name": "agents"}
                                }
                            }
                        ]
                    },
                }
            },
        },
        release_name="prod",
    )

    assert set(policies.keys()) == {
        "prod-ulakrss-web-ingress",
        "prod-ulakrss-api-ingress",
        "prod-ulakrss-mcp-ingress",
    }

    api_rules = policies["prod-ulakrss-api-ingress"]["spec"]["ingress"]
    assert len(api_rules) == 1
    assert api_rules[0]["ports"] == [{"protocol": "TCP", "port": 8000}]
    assert api_rules[0]["from"] == [
        {
            "podSelector": {
                "matchLabels": {
                    "app.kubernetes.io/name": "ulakrss",
                    "app.kubernetes.io/instance": "prod",
                    "app.kubernetes.io/component": "mcp",
                }
            }
        }
    ]

    mcp_rules = policies["prod-ulakrss-mcp-ingress"]["spec"]["ingress"]
    assert len(mcp_rules) == 1
    assert mcp_rules[0]["ports"] == [{"protocol": "TCP", "port": 8001}]
    assert mcp_rules[0]["from"] == [
        {"namespaceSelector": {"matchLabels": {"kubernetes.io/metadata.name": "agents"}}}
    ]


def test_all_three_ingresses_custom_ports_and_extra_from(tmp_path: Path) -> None:
    policies = _render_network_policies(
        tmp_path,
        {
            "web": {"enabled": True, "port": 9080},
            "api": {"port": 9000},
            "mcp": {"enabled": True, "port": 9001, "ingress": {"enabled": True}},
            "ingress": {"enabled": True},
            "apiIngress": {"enabled": True},
            "networkPolicy": {
                "ingress": {
                    "enabled": True,
                    "controllerPeers": [
                        {
                            "namespaceSelector": {
                                "matchLabels": {"kubernetes.io/metadata.name": "kube-system"}
                            },
                            "podSelector": {"matchLabels": {"app.kubernetes.io/name": "traefik"}},
                        }
                    ],
                    "api": {
                        "extraFrom": [
                            {
                                "namespaceSelector": {
                                    "matchLabels": {"kubernetes.io/metadata.name": "monitoring"}
                                }
                            }
                        ]
                    },
                }
            },
        },
    )

    assert policies["ulakrss-web-ingress"]["spec"]["ingress"][0]["ports"] == [
        {"protocol": "TCP", "port": 9080}
    ]
    api_rules = policies["ulakrss-api-ingress"]["spec"]["ingress"]
    assert len(api_rules) == 2
    assert api_rules[0]["ports"] == [{"protocol": "TCP", "port": 9000}]
    assert api_rules[1]["ports"] == [{"protocol": "TCP", "port": 9000}]
    assert len(api_rules[1]["from"]) == 2
    assert policies["ulakrss-mcp-ingress"]["spec"]["ingress"][0]["ports"] == [
        {"protocol": "TCP", "port": 9001}
    ]


def test_web_disabled_and_mcp_allow_disabled(tmp_path: Path) -> None:
    policies = _render_network_policies(
        tmp_path,
        {
            "web": {"enabled": False},
            "mcp": {"enabled": True},
            "networkPolicy": {
                "ingress": {
                    "enabled": True,
                    "api": {"allowFromMcp": False},
                }
            },
        },
    )
    assert set(policies.keys()) == {"ulakrss-api-ingress", "ulakrss-mcp-ingress"}
    assert policies["ulakrss-api-ingress"]["spec"]["ingress"] == []
    assert policies["ulakrss-mcp-ingress"]["spec"]["ingress"] == []


def test_does_not_infer_controller_from_ingress_class_name(tmp_path: Path) -> None:
    policies = _render_network_policies(
        tmp_path,
        {
            "ingress": {"enabled": True, "className": "traefik"},
            "apiIngress": {"enabled": True, "className": "traefik"},
            "networkPolicy": {"ingress": {"enabled": True}},
        },
    )
    assert policies["ulakrss-web-ingress"]["spec"]["ingress"] == []
    assert policies["ulakrss-api-ingress"]["spec"]["ingress"] == []


def test_egress_and_ingress_enabled_together_distinct_names(tmp_path: Path) -> None:
    policies = _render_network_policies(
        tmp_path,
        {
            "web": {"enabled": True},
            "mcp": {"enabled": True},
            "networkPolicy": {
                "enabled": True,
                "ingress": {"enabled": True},
            },
        },
    )
    assert set(policies.keys()) == {
        "ulakrss-egress",
        "ulakrss-web-egress",
        "ulakrss-mcp-egress",
        "ulakrss-web-ingress",
        "ulakrss-api-ingress",
        "ulakrss-mcp-ingress",
    }


def test_partial_network_policy_ingress_values_no_nil_pointer(tmp_path: Path) -> None:
    """Simulates helm upgrade --reuse-values where nested ingress dicts may be omitted."""
    policies = _render_network_policies(
        tmp_path,
        {
            "networkPolicy": {
                "ingress": {
                    "enabled": True,
                    "web": None,
                    "api": None,
                    "mcp": None,
                }
            }
        },
    )
    assert policies == {}
