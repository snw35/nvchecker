FROM python:3.14.8-alpine3.24 AS wheelbuilder

ENV PYALPM_VERSION 0.12.0

# Never hardcode the CPython ABI tag (cp3XX) in the wheel filenames below: the
# automated updater moves the python base image (BASE / BASE_WHEELBUILDER) and
# with it the interpreter's ABI tag, so a pinned ABI-tag path stops existing as
# soon as the base becomes python 3.15. Build the wheel, then discover the
# filename pip actually produced, repair it, and assert the repair landed.
RUN apk --upgrade --no-cache add \
    build-base \
    pacman-dev \
    pkgconf \
    git \
    patchelf \
  && pip install --no-cache-dir \
    meson-python \
    pytest \
    auditwheel \
    ninja \
  && git clone --depth 1 --branch ${PYALPM_VERSION} https://gitlab.archlinux.org/archlinux/pyalpm.git \
  && pip wheel -w /wheelhouse --no-deps --no-build-isolation /pyalpm \
  && mkdir -p /wheelhouse/repaired \
  && built_wheel="$(ls /wheelhouse/pyalpm-${PYALPM_VERSION}-*.whl)" \
  && auditwheel repair -w /wheelhouse/repaired/ "${built_wheel}" --strip \
  && repaired_wheel="$(ls /wheelhouse/repaired/pyalpm-${PYALPM_VERSION}-*.whl)" \
  && auditwheel show "${repaired_wheel}"

FROM python:3.14.8-alpine3.24

ENV TORNADO_VERSION 6.5.10
ENV PYCURL_VERSION 7.48.0
ENV NVCHECKER_VERSION 2.22
ENV PACKAGING_VERSION 26.3
ENV AWESOMEVERSION_VERSION 25.8.0
ENV PYALPM_VERSION 0.12.0

COPY docker-entrypoint.sh /
# The repaired wheel carries a version-dependent ABI tag, so copy the whole
# directory and let the shell glob resolve it at install time.
COPY --from=wheelbuilder /wheelhouse/repaired/ /tmp/pyalpm-wheel/

RUN apk --upgrade --no-cache add \
    bash \
  && apk --no-cache --virtual build.deps add \
    curl-dev \
    build-base \
  && pip install --no-cache-dir \
    tornado==${TORNADO_VERSION}\
    pycurl==${PYCURL_VERSION} \
    nvchecker==${NVCHECKER_VERSION} \
    packaging==${PACKAGING_VERSION} \
    awesomeversion==${AWESOMEVERSION_VERSION} \
    /tmp/pyalpm-wheel/pyalpm-*.whl \
  && apk del build.deps \
  && pip cache purge \
  && rm -rf /tmp/pyalpm-wheel \
  && chmod +x /docker-entrypoint.sh \
  && nvchecker --help

ENTRYPOINT ["/docker-entrypoint.sh"]

CMD ["nvchecker"]
