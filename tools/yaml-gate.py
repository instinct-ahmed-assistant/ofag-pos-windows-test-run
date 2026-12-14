#!/usr/bin/env python3
"""YAML gate for this repository's workflow files.

A workflow file that does not parse is refused whole by GitHub: the run record
appears with zero jobs and 0.0s duration, and nothing dispatches until someone
notices. One unquoted colon in a step name is enough (commit 8abeb13, which
stopped the queue for seven minutes). This gate is the mechanical check before
the push, the same way claim-gate.ps1 is the mechanical check before the app
launches.

Runs from .githooks/pre-push (blocks the push) and from
.github/workflows/yaml-gate.yml (blocks a clone that has no hook enabled).

Every file under .github/workflows/ is parsed. On failure it prints file, line
and column and exits 1. It also rejects a key repeated in the same mapping,
which YAML silently accepts by keeping the last one, and requires a trigger
block and a non-empty jobs block.
"""
import os
import sys

try:
    import yaml
except ImportError:
    print("YAML GATE FAILED: pyyaml is not installed, so the gate cannot run "
          "and fails closed (pip install pyyaml)")
    sys.exit(2)


class DuplicateKeyLoader(yaml.SafeLoader):
    """SafeLoader that refuses a key repeated in the same mapping."""


def _construct_mapping(loader, node, deep=False):
    seen = {}
    for key_node, value_node in node.value:
        key = loader.construct_object(key_node, deep=deep)
        try:
            hash(key)
        except TypeError:
            continue
        if key in seen:
            raise yaml.constructor.ConstructorError(
                "while constructing a mapping", node.start_mark,
                "found a duplicate key %r" % (key,), key_node.start_mark)
        seen[key] = loader.construct_object(value_node, deep=deep)
    return seen


DuplicateKeyLoader.add_constructor(
    yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, _construct_mapping)



def job_shape_problems(doc, label):
    """Each job must be a mapping that can actually run."""
    problems = []
    jobs = doc.get("jobs")
    if not isinstance(jobs, dict):
        return problems
    for name, job in jobs.items():
        if not isinstance(job, dict):
            problems.append("%s: job %r is not a mapping" % (label, name))
            continue
        if "uses" not in job and "runs-on" not in job:
            problems.append("%s: job %r has neither 'runs-on' nor 'uses', so GitHub cannot place it" % (label, name))
        steps = job.get("steps")
        if steps is not None and not isinstance(steps, list):
            problems.append("%s: job %r has a 'steps' key that is not a list" % (label, name))
    return problems


def check(path, label):
    """Return a list of failure lines for one workflow file."""
    try:
        with open(path, encoding="utf-8") as fh:
            doc = yaml.load(fh, Loader=DuplicateKeyLoader)
    except yaml.MarkedYAMLError as exc:
        mark = exc.problem_mark or exc.context_mark
        where = "%s:%d:%d" % (label, mark.line + 1, mark.column + 1) if mark else label
        return ["%s: %s" % (where, exc.problem or exc.context or "YAML error")]
    except yaml.YAMLError as exc:
        return ["%s: %s" % (label, exc)]
    except OSError as exc:
        return ["%s: %s" % (label, exc)]

    problems = []
    if not isinstance(doc, dict):
        return ["%s: the file is not a mapping" % label]
    # PyYAML resolves the bare key `on` to True; GitHub reads it as "on".
    if "on" not in doc and True not in doc:
        problems.append("%s: no 'on:' trigger block" % label)
    jobs = doc.get("jobs")
    if not isinstance(jobs, dict) or not jobs:
        problems.append("%s: no jobs" % label)
    else:
        problems.extend(job_shape_problems(doc, label))
    return problems


def main(argv):
    root = os.path.abspath(argv[1] if len(argv) > 1 else ".")
    wf = os.path.join(root, ".github", "workflows")
    if not os.path.isdir(wf):
        print("YAML GATE FAILED: no .github/workflows directory under %s" % root)
        return 2
    files = sorted(
        os.path.join(wf, name) for name in os.listdir(wf)
        if name.endswith((".yml", ".yaml"))
    )
    if not files:
        print("YAML GATE FAILED: no workflow files under %s" % wf)
        return 2
    failures = []
    for path in files:
        label = os.path.relpath(path, root)
        problems = check(path, label)
        if problems:
            failures.extend(problems)
        else:
            print("OK   %s" % label)
    if failures:
        print("")
        for line in failures:
            print("FAIL %s" % line)
        print("YAML GATE FAILED: %d problem(s); GitHub would refuse to load these files and nothing would dispatch."
              % len(failures))
        return 1
    print("YAML GATE PASSED: %d workflow files parse." % len(files))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
