#! /usr/bin/env atf-sh

. $(atf_get_srcdir)/test_environment.sh

tests_init \
	dependency_priority_a_higher \
	dependency_priority_b_higher \
	dependency_priority_equal

# Build pkgA (which depends on pkgB) and pkgB into two repositories that
# differ only in priority, then install pkgA and report which repository
# each package was taken from.
#
# $1 - priority of repoA
# $2 - priority of repoB
priority_setup() {
	cat << EOF > pkgA.ucl
name: pkgA
origin: misc/pkgA
version: "1.0"
maintainer: test
categories: [test]
comment: a test
www: http://test
prefix: /usr/local
desc: <<EOD
Yet another test
EOD
deps: {
	pkgB: {
		origin: "misc/pkgB",
		version: "1.0"
	}
}
EOF

	cat << EOF > pkgB.ucl
name: pkgB
origin: misc/pkgB
version: "1.0"
maintainer: test
categories: [test]
comment: a test
www: http://test
prefix: /usr/local
desc: <<EOD
Yet another test
EOD
EOF

	mkdir -p reposconf repoA repoB
	cat << EOF > reposconf/repos.conf
repoA: {
	url: file://${TMPDIR}/repoA,
	enabled: true,
	priority: $1
}
repoB: {
	url: file://${TMPDIR}/repoB,
	enabled: true,
	priority: $2
}
EOF

	for r in repoA repoB; do
		for p in pkgA pkgB; do
			atf_check \
				-o ignore \
				-e empty \
				-s exit:0 \
				pkg create -o ${TMPDIR}/${r} -M ./${p}.ucl
		done
		atf_check \
			-o ignore \
			-e empty \
			-s exit:0 \
			pkg repo ${TMPDIR}/${r}
	done

	atf_check \
		-o save:${TMPDIR}/install.out \
		-e ignore \
		-s exit:0 \
		pkg -o REPOS_DIR="${TMPDIR}/reposconf" \
		    -o PKG_CACHEDIR="${TMPDIR}" install -y pkgA
}

# pkg prints the chosen repository next to each package it is about to
# install ("\tpkgA: 1.0 [repoA]"), which is the only place that decision is
# reported.  "pkg query %R" is not usable here: it comes back empty for
# packages installed in this environment.
repo_of() {
	sed -n "s/.*[[:space:]]$1: 1\.0 \[\(.*\)\]/\1/p" ${TMPDIR}/install.out
}

# Assert that both pkgA and its dependency pkgB came from $1.
assert_both_from() {
	_a=$(repo_of pkgA)
	_b=$(repo_of pkgB)
	if [ "${_a}" != "$1" ] || [ "${_b}" != "$1" ]; then
		atf_fail "expected both from '$1', got pkgA from '${_a}' and pkgB from '${_b}'"
	fi
}

# The requested package and its dependency must come from the same
# repository, whichever one that is.  Splitting a dependency set across
# repositories is what produces packages built with mismatched options.
assert_same_repo() {
	_a=$(repo_of pkgA)
	_b=$(repo_of pkgB)
	if [ -z "${_a}" ] || [ -z "${_b}" ]; then
		atf_fail "could not determine source repositories (pkgA='${_a}' pkgB='${_b}')"
	fi
	if [ "${_a}" != "${_b}" ]; then
		atf_fail "pkgA came from '${_a}' but its dependency pkgB came from '${_b}'"
	fi
}

dependency_priority_a_higher_body() {
	priority_setup 10 5
	assert_both_from repoA
}

dependency_priority_b_higher_body() {
	priority_setup 5 10
	assert_both_from repoB
}

# Both repositories at the default priority.  Neither
# pkg_jobs_universe_select_max_prio() (no repo has a priority greater than
# the initial max of 0) nor pkg_jobs_universe_select_max_ver() (the
# versions are identical) can choose, so
# pkg_jobs_universe_select_candidate() falls through to returning the head
# of the candidate chain -- which is whichever repository happened to be
# queried first for that package, and differs between the requested
# package and its dependency.
dependency_priority_equal_body() {
	priority_setup 0 0
	assert_same_repo
}
