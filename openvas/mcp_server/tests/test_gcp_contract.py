"""GcpBackend's Compute Engine calls against the real Google library, offline.

The fakes in test_gcp_backend.py once accepted arguments that the real client rejects.
Here the client is autospecced and the request types are real, so a wrong argument fails.
"""

from unittest.mock import MagicMock, create_autospec

import pytest

from openvas_mcp.config import Settings

compute_v1 = pytest.importorskip("google.cloud.compute_v1")


@pytest.fixture
def backend():
    from openvas_mcp.backends.gcp import GcpBackend

    s = Settings(
        cloud="gcp",
        gcp_project="p",
        gcp_zone="us-central1-a",
        instance_template="projects/p/global/instanceTemplates/openvas-scan-1",
        instance_prefix="openvas-scan",
        bucket="b",
    )
    return GcpBackend(s, compute=create_autospec(compute_v1.InstancesClient, instance=True), storage_client=MagicMock())


def test_list_call(backend):
    backend.compute.list.return_value = []
    assert backend.active_scans() == []
    request = backend.compute.list.call_args.kwargs["request"]
    assert (request.project, request.zone) == ("p", "us-central1-a")
    assert "openvas-scan" in request.filter


def test_insert_call(backend):
    scan_id = backend.start_scan("Alice", ["10.10.4.0/24"], {})["scan_id"]
    request = backend.compute.insert.call_args.kwargs["request"]
    assert request.source_instance_template.endswith("openvas-scan-1")
    assert request.instance_resource.name == scan_id
    assert request.instance_resource.labels["requested-by"] == "alice"


def test_get_and_delete_calls(backend):
    backend.stop_scan("openvas-scan-x", "alice", force=True)
    backend.compute.get.assert_called_once_with(project="p", zone="us-central1-a", instance="openvas-scan-x")
    backend.compute.delete.assert_called_once_with(project="p", zone="us-central1-a", instance="openvas-scan-x")
