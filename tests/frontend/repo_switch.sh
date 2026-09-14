#! /usr/bin/env atf-sh

. $(atf_get_srcdir)/test_environment.sh

# https://github.com/freebsd/pkg/issues/1783
#
# A package installed from one repository must still be upgraded when another
# configured repository carries a newer build of it, in either direction, and
# must stay where it is when the versions are equal.

tests_init \
	upgrade_switches_repo_on_newer_version \
	upgrade_stays_put_on_equal_version

mkpkg() {
	# mkpkg <repodir> <version>
	cat << EOF > pkg.ucl
name: test
origin: misc/test
version: "$2"
maintainer: test
categories: [test]
comment: a test
www: http://test
prefix: /usr/local
desc: <<EOD
Yet another test
EOD
EOF
	atf_check -o ignore -e empty -s exit:0 \
		pkg create -o ${TMPDIR}/$1 -M ./pkg.ucl
	atf_check -o ignore -e empty -s exit:0 pkg repo ${TMPDIR}/$1
}

# An empty repository directory makes "pkg update" fail, so repoB is only
# configured once it holds something.
conf_one() {
	mkdir -p reposconf
	cat << EOF > reposconf/repos.conf
repoA: { url: file://${TMPDIR}/repoA, enabled: true }
EOF
}

conf_both() {
	cat << EOF > reposconf/repos.conf
repoA: { url: file://${TMPDIR}/repoA, enabled: true }
repoB: { url: file://${TMPDIR}/repoB, enabled: true }
EOF
}

PKG="pkg -o REPOS_DIR=${TMPDIR}/reposconf -o PKG_CACHEDIR=${TMPDIR}"

upgrade_switches_repo_on_newer_version_body() {
	mkdir -p repoA repoB
	conf_one
	mkpkg repoA 1.0
	atf_check -o ignore -e ignore -s exit:0 ${PKG} install -y test

	# repoB publishes a newer build: pkg must move to it.
	mkpkg repoB 1.0_1
	conf_both
	atf_check -o match:"test: 1\.0 -> 1\.0_1 \[repoB\]" -e ignore -s exit:0 \
		${PKG} upgrade -y

	# repoA then publishes something newer still: pkg must move back.
	mkpkg repoA 1.1
	atf_check -o match:"test: 1\.0_1 -> 1\.1 \[repoA\]" -e ignore -s exit:0 \
		${PKG} upgrade -y
}

upgrade_stays_put_on_equal_version_body() {
	mkdir -p repoA repoB
	conf_one
	mkpkg repoA 1.0
	atf_check -o ignore -e ignore -s exit:0 ${PKG} install -y test

	# Same version in both repositories: nothing to do, and in particular
	# no reinstall from the other repository on every run.
	mkpkg repoB 1.0
	conf_both
	atf_check -o match:"Your packages are up to date" -e ignore -s exit:0 \
		${PKG} upgrade -y
	atf_check -o match:"Your packages are up to date" -e ignore -s exit:0 \
		${PKG} upgrade -y
}
