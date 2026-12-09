PKG_CODE="SSTgit"
VERSION="2.53.0"
URL="https://www.kernel.org/pub/software/scm/git/git-2.53.0.tar.gz"
URL_MAN="https://www.kernel.org/pub/software/scm/git/git-manpages-2.53.0.tar.gz"
SHA256="429dc0f5fe5f14109930cdbbb588c5d6ef5b8528910f0d738040744bebdc6275"
SHA256_MAN="4954390466c125e82dce4a978dd1dadda13a916564d908cfdbd319f2e174a8ae"

build_git() {
    banner "Building: git ${VERSION}"
    local dest="${STAGING}/git"
    rm -rf "$dest" "${WORK}/git-${VERSION}"

    download "${URL}" "${SOURCES}/git-${VERSION}.tar.gz"
    download "${URL_MAN}" "${SOURCES}/git-manpages-${VERSION}.tar.gz"
    verify_sha256 "${SOURCES}/git-${VERSION}.tar.gz" "${SHA256}" || return 1
    verify_sha256 "${SOURCES}/git-manpages-${VERSION}.tar.gz" "${SHA256_MAN}" || return 1
    cd "$WORK" && tar xf "${SOURCES}/git-${VERSION}.tar.gz"

    cd "${WORK}/git-${VERSION}"

    # NOTE: previous Solaris 7 workarounds for <stdint.h> and SCNuMAX
    # have been removed.  libsolcompat override headers at
    # the sysroot provides stdint.h and inttypes.h
    # with full C99 integer types — GCC finds them automatically.
    # Adding new sed patches here would be a workaround — fix in
    # libsolcompat instead per project policy.

    # fileno() macro void* dereference workaround (genuine git issue,
    # not a Solaris compatibility gap — keep)
    if [ -f http.c ]; then
        sed -i 's/ftruncate(fileno(result)/ftruncate(fileno((FILE*)result)/' http.c
    fi

    ensure_deps git

    # git uses its own build system (config.mak), not autoconf
    log "  Creating config.mak for cross-compilation..."
    cat > config.mak << CONFIGEOF
V=1
prefix=${PREFIX}
CC=${CC}
AR=${AR}

# SHELL: host path for build tools; SHELL_PATH: embedded in scripts for target
SHELL=/bin/bash
PERL_PATH=${PREFIX}/bin/perl
SHELL_PATH=${PREFIX}/bin/bash
SANE_TOOL_PATH=${PREFIX}/bin

# Cross-compilation flags.
# The sysroot now provides all POSIX/C99 declarations via sysroot-prep
# patches — no explicit -D overrides needed for standard constants.
BASIC_CFLAGS += -std=gnu99 -I${SYSROOT}${PREFIX}/include ${COMMON_CFLAGS} -UHAVE_SYSINFO
BASIC_LDFLAGS += ${COMMON_LDFLAGS}
EXTLIBS += ${COMMON_LIBS} -lz

# Override uname-based detection (build host is Linux, target is SunOS)
uname_S = SunOS
uname_R = 5.7

# Unset Linux-specific features that leak from config.mak.uname
NO_STRLCPY =
HAVE_PATHS_H =
LIBC_CONTAINS_LIBINTL =
HAVE_SYNC_FILE_RANGE =
HAVE_GETDELIM = YesPlease
HAVE_PLATFORM_PROCINFO =
HAVE_SYSINFO =
PROCFS_EXECUTABLE_PATH =
COMPAT_OBJS =

# Solaris 7 specifics
HAVE_ALLOCA_H = YesPlease
HAVE_CLOCK_GETTIME = YesPlease
HAVE_CLOCK_MONOTONIC = YesPlease
# Solaris 7 has no librt; libsolcompat (via sol2.h LIB_SPEC) provides
# clock_gettime. Tier 1 audit: drop NEEDS_LIBRT so git stops asking for
# a library that doesn't exist on the target.
NEEDS_LIBRT =
NO_GETTEXT = YesPlease
HAVE_STRINGS_H = YesPlease
NO_STRCASESTR =
NO_MEMMEM =
NO_MKDTEMP =
NO_REGEX = YesPlease
NO_MSGFMT_EXTENDED_OPTIONS = YesPlease
HAVE_DEV_TTY = YesPlease
# Shared linker flags already set the target runtime path.
CC_LD_DYNPATH =
NEEDS_RESOLV = YesPlease
NO_IPV6 = YesPlease
NO_SOCKADDR_STORAGE =
NO_UNSETENV =
NO_SETENV =
NO_STRTOUMAX =
FREAD_READS_DIRECTORIES = UnfortunatelyYes
SNPRINTF_RETURNS_BOGUS = YesPlease
NO_STRTOK_R =
NO_TCLTK = YesPlease

# Library options
USE_LIBPCRE2 = YesPlease
LIBPCREDIR = ${SYSROOT}${PREFIX}
NEEDS_LIBICONV = YesPlease
ICONVDIR = ${SYSROOT}${PREFIX}
NO_INSTALL_HARDLINKS = YesPlease
NO_PYTHON = YesPlease
CURLDIR = ${SYSROOT}${PREFIX}
CURL_LDFLAGS = -lcurl -lssl -lcrypto
EXPATDIR = ${SYSROOT}${PREFIX}
CSPRNG_METHOD = openssl

INSTALL = install
TAR = tar
DESTDIR = ${dest}
CONFIGEOF

    # git's build recipes invoke $(SHELL_PATH) — symlink so they find bash
    mkdir -p "$(dirname "${PREFIX}/bin/bash")"
    ln -sf /bin/bash "${PREFIX}/bin/bash" 2>/dev/null || true

    log "  Building git..."
    logged_make "${LOGS}/git-make.log" -j"${NPROC}" \
        SHELL=/bin/bash \
        NO_CROSS_DIRECTORY_HARDLINKS=1

    log "  Installing git to staging..."
    logged_make "${LOGS}/git-install.log" install DESTDIR="${dest}" SHELL=/bin/bash

    log "  Installing git man pages..."
    mkdir -p "${dest}${PREFIX}/share/man"
    cd "${dest}${PREFIX}/share/man"
    tar xf "${SOURCES}/git-manpages-${VERSION}.tar.gz"

    # Fix git symlink in libexec (directory may not exist if make install skipped it)
    if [ -d "${dest}${PREFIX}/libexec/git-core" ]; then
        rm -f "${dest}${PREFIX}/libexec/git-core/git"
        ln -sf "${PREFIX}/bin/git" "${dest}${PREFIX}/libexec/git-core/git"
    fi

    pkg_staging "${PKG_CODE}" "${VERSION}" "${dest}" "${PACKAGES_DIR}/git"
}
