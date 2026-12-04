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
  libsysprof-capture,
  gsl,

  cmake,
  pkg-config,

  libpcap,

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
  ncurses ? null,

  # generates a monolib including all shared libs alongside them
  asMonolib ? false,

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
  version = "47";

  src = fetchFromGitLab {
    owner = "nsnam";
    repo = "ns-3-dev";
    rev = "ns-3.${finalAttrs.version}";
    hash = "sha256-Av5Ret1v4RLafvYvUtCEh4Xb1ZwU3CgNOcDlRJrJsn8=";
  };

  patches = [ ./fix-unused-var.patch ];

  outputs = [ "out" ];

  nativeBuildInputs = [
    cmake
    pkg-config
  ]
  ++ lib.optionals pythonSupport [
    pythonEnv
  ];

  # ncurses is a hidden dependency of waf when checking python
  buildInputs =
    lib.optionals pythonSupport [
      castxml
      ncurses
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
      pythonEnv
      sqlite.dev
      gsl
      boost
      eigen
      root # provides cppyy
      glib.out
      glib.dev
      libsysprof-capture
      pcre2.dev
      libpcap
      gtk3-x11.dev
      harfbuzz
      freetype
      jansson
    ];

  propagatedBuildInputs = [ pythonEnv ];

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
  # e.g. use `ns-3.pythonModule` inside a `python3.withPackages`
  passthru = lib.optionalAttrs pythonSupport {
    pythonModule = pythonEnv;
  };

  cmakeFlags = [
    "-DNS3_ASSERT=ON"
    "-DNS3_DES_METRICS=ON"
    "-DNS3_EXAMPLES=OFF"
    "-DNS3_LOG=ON"
    "-DGTK3_GLIBCONFIG_INCLUDE_DIR=${glib.out}/lib/glib-2.0/include"
    "-DNS3_GTK3=ON"
  ]
  ++ lib.optionals asMonolib "-DNS3_MONOLIB=ON"
  ++ lib.optional pythonSupport [
    "-DPython3_LIBRARY_DIRS=${pythonEnv}/lib"
    "-DPython3_INCLUDE_DIRS=${pythonEnv}/include"
    "-DPython3_EXECUTABLE=${pythonEnv}/bin/python"
    "-DNS3_BINDINGS_INSTALL_DIR=${pythonEnv.sitePackages}"
    "-DNS3_PYTHON_BINDINGS=ON"
  ]
  ++ lib.optional finalAttrs.finalPackage.doCheck "-DNS3_TESTS=ON";

  # strictoverflow prevents clang from discovering pyembed when bindings
  hardeningDisable = [
    "fortify"
    "strictoverflow"
  ];

  meta = {
    homepage = "http://www.nsnam.org";
    license = lib.licenses.gpl3;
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
