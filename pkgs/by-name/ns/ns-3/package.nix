{
  stdenv,
  fetchFromGitLab,
  python3,
  libxml2,
  sqlite,

  boost,
  eigen,
  gtk3-x11,
  root,
  glib,
  pcre2,
  gsl,

  cmake,
  pkg-config,

  libpcap,
  libsysprof-capture,

  jansson,

  harfbuzz,
  freetype,

  # for binding generation
  castxml ? null,
  cppyy ? null,

  # can take a long time, generates > 30000 images/graphs
  enableDoxygen ? false,

  # very long
  withManual ? false,
  doxygen ? null,
  graphviz ? null,
  imagemagick ? null,
  # for manual, texlive is used to get latexmk and the
  # epstopdf binary. building manual still fails though
  dia,
  ghostscript ? null,
  texliveMedium ? null,

  # generates python bindings
  pythonSupport ? true,

  lib,
}:

let
  pythonEnv = python3.withPackages (
    ps:
    lib.optional withManual ps.sphinx
    ++ lib.optionals pythonSupport (
      with ps;
      [
        pybindgen
        pygccxml
        cppyy
      ]
    )
  );
in
stdenv.mkDerivation (finalAttrs: {
  pname = "ns-3";
  version = "49";

  src = fetchFromGitLab {
    owner = "nsnam";
    repo = "ns-3-dev";
    rev = "ns-3.${finalAttrs.version}";
    hash = "sha256-jYUWhpPxGnOjN11IiSzkCW2bqA7YxbgLYaX3NUW2vHI=";
  };

  outputs = [ "out" ];

  nativeBuildInputs = [
    cmake
    pkg-config
  ];

  propagatedNativeBuildInputs = [ pythonEnv ];

  buildInputs =
    lib.optionals pythonSupport [
      castxml
    ]
    ++ lib.optionals enableDoxygen [
      doxygen
      graphviz
      imagemagick
    ]
    ++ lib.optionals withManual [
      dia
      ghostscript
      imagemagick
      texliveMedium
    ]
    ++ [
      libxml2
      sqlite.dev
      gsl
      boost
      eigen
      root # provides cppyy
      glib.out
      glib.dev
      pcre2 # required by glib-2.0
      libpcap
      libsysprof-capture
      gtk3-x11.dev
      harfbuzz
      freetype
      jansson
    ];

  preConfigure = ''
     substituteInPlace src/tap-bridge/CMakeLists.txt \
       --replace-fail '-DTAP_CREATOR="''${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/src/tap-bridge/' "-DTAP_CREATOR=\"$out/libexec/ns3/"

    substituteInPlace src/fd-net-device/CMakeLists.txt \
      --replace-fail '-DRAW_SOCK_CREATOR="''${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/src/fd-net-device/' "-DRAW_SOCK_CREATOR=\"$out/libexec/ns3/"

    substituteInPlace src/fd-net-device/CMakeLists.txt \
      --replace-fail '-DTAP_DEV_CREATOR="''${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/src/fd-net-device/' "-DTAP_DEV_CREATOR=\"$out/libexec/ns3/"
  '';

  doCheck = false;

  buildTargets =
    "build" + lib.optionalString enableDoxygen " doxygen" + lib.optionalString withManual "sphinx";

  # to prevent fatal error: 'backward_warning.h' file not found
  env.CXXFLAGS = "-D_GLIBCXX_PERMIT_BACKWARD_HASH";

  # Make generated python bindings discoverable in customized python environment
  passthru = lib.optionalAttrs pythonSupport {
    pythonModule = pythonEnv;
  };

  cmakeFlags = [
    "-DNS3_DES_METRICS=ON"
    "-DNS3_LOG=ON"
    "-DNS3_ASSERT=ON"
    "-DNS3_GTK3=ON"
    "-DGTK3_GLIBCONFIG_INCLUDE_DIR=${glib.out}/lib/glib-2.0/include"
  ]
  ++ lib.optional pythonSupport [
    "-DPython3_LIBRARY_DIRS=${pythonEnv}/lib"
    "-DPython3_INCLUDE_DIRS=${pythonEnv}/include"
    "-DPython3_EXECUTABLE=${pythonEnv}/bin/python"
    "-DNS3_PYTHON_BINDINGS=ON"
    "-DNS3_BINDINGS_INSTALL_DIR=${pythonEnv.sitePackages}"
  ]
  ++ lib.optional finalAttrs.finalPackage.doCheck "-DNS3_TESTS=ON";

  # strictoverflow prevents clang from discovering pyembed when bindings
  hardeningDisable = [
    "fortify"
    "strictoverflow"
  ];

  meta = {
    homepage = "http://www.nsnam.org";
    # The repo contains multiple licences but the code is mainly licensed under
    # the GPLv2-only license
    # https://github.com/nsnam/ns-3-dev-git/tree/3e18906af20532e2e0433c3522b3d7977aee9d2d/LICENSES
    license = lib.licenses.gpl2Only;
    description = "Discrete time event network simulator";
    platforms = with lib.platforms; unix;
    maintainers = with lib.maintainers; [
      teto
      rgrunbla
    ];
    # never built on aarch64-darwin since first introduction in nixpkgs
    broken =
      stdenv.hostPlatform.isDarwin || (stdenv.hostPlatform.isLinux && stdenv.hostPlatform.isAarch64);
  };
})
