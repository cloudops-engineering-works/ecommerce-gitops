#!/usr/bin/env python3

from pathlib import Path
import yaml


class UniqueLoader(yaml.SafeLoader):
    pass


def unique_mapping(loader, node):
    loader.flatten_mapping(node)
    result = {}

    for key_node, value_node in node.value:
        key = loader.construct_object(key_node)

        if key in result:
            raise ValueError(f"Duplicate YAML key: {key}")

        result[key] = loader.construct_object(value_node)

    return result


UniqueLoader.add_constructor(
    yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG,
    unique_mapping,
)


def load(path):
    return yaml.load(
        Path(path).read_text(),
        Loader=UniqueLoader,
    )



# Treat the YAML value indicator as a string scalar.
UniqueLoader.add_constructor(
    "tag:yaml.org,2002:value",
    yaml.SafeLoader.construct_scalar,
)

def documents(path):
    return [
        doc for doc in yaml.load_all(
            Path(path).read_text(),
            Loader=UniqueLoader,
        )
        if doc is not None
    ]


versions = dict(
    line.split("=", 1)
    for line in Path("platform/versions.env").read_text().splitlines()
    if line.strip() and not line.startswith("#")
)

for name, variable in {
    "traefik": "TRAEFIK_CHART_VERSION",
    "monitoring": "MONITORING_CHART_VERSION",
    "loki": "LOKI_CHART_VERSION",
    "alloy": "ALLOY_CHART_VERSION",
}.items():
    app = load(f"applications/platform/{name}.yaml")

    assert app["spec"]["sources"][0]["targetRevision"] == versions[variable]

    print(f"[PASS] {name} version consistency")


for env in ("staging", "production"):
    for component in ("backend", "frontend"):
        values = load(
            f"environments/{env}/{component}-values.yaml"
        )

        app = load(
            f"applications/{env}/{component}.yaml"
        )

        expected_repo = (
            "ghcr.io/cloudops-engineering-works/"
            f"ecommerce-{component}"
        )

        assert values["image"]["repository"] == expected_repo
        assert values["image"]["tag"]

        assert app["spec"]["destination"]["namespace"] == env

        assert app["spec"]["source"]["helm"]["valueFiles"] == [
            f"../../environments/{env}/{component}-values.yaml"
        ]

        docs = documents(
            f".rendered/{env}-{component}.yaml"
        )

        deployments = {
            doc["metadata"]["name"]: doc
            for doc in docs
            if doc["kind"] == "Deployment"
        }

        if component == "backend":
            expected = {
                "ecommerce-backend-api": 3 if env == "production" else 1,
                "ecommerce-backend-worker": 2 if env == "production" else 1,
            }
        else:
            expected = {
                "ecommerce-frontend": 3 if env == "production" else 1,
            }

        assert set(deployments) == set(expected)

        for name, replicas in expected.items():
            deployment = deployments[name]

            assert deployment["spec"]["replicas"] == replicas

            pod = deployment["spec"]["template"]["spec"]

            assert pod["automountServiceAccountToken"] is False

            for container in pod["containers"]:
                assert container["image"] == (
                    f'{expected_repo}:{values["image"]["tag"]}'
                )

                assert container["resources"]["requests"]
                assert container["resources"]["limits"]
                assert container["livenessProbe"]
                assert container["readinessProbe"]

        print(f"[PASS] {env}/{component} workload contracts")


for path in Path(".rendered").rglob("*.yaml"):
    docs = documents(path)

    assert docs, f"Empty manifest: {path}"

    for doc in docs:
        assert "apiVersion" in doc
        assert "kind" in doc

    print(f"[PASS] YAML structure: {path}")


print("[PASS] Manifest integration validation completed")
