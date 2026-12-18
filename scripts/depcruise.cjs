module.exports = {
  forbidden: [
    {
      name: "no-cross-feature",
      severity: "error",
      from: { path: "^src/features/([^/]+)/", pathNot: "^src/features/shell/" },
      to: { path: "^src/features/", pathNot: "^src/features/$1/" },
    },
    {
      name: "no-unshared-in-shared",
      severity: "warn",
      from: { path: "^src/" },
      module: { path: "^src/shared/", pathNot: "\\.test\\.", numberOfDependentsLessThan: 2 },
    },
    { name: "no-circular", severity: "error", from: {}, to: { circular: true } },
    {
      name: "no-orphans",
      severity: "warn",
      from: { orphan: true, pathNot: ["\\.d\\.ts$", "\\.test\\.", "(^|/)test/", "main\\.tsx$", "routeTree\\.gen\\.ts$", "\\.css$"] },
      to: {},
    },
  ],
  options: {
    doNotFollow: { path: "node_modules" },
    exclude: { path: "routeTree\\.gen\\.ts$" },
    tsPreCompilationDeps: true,
    tsConfig: { fileName: require("node:fs").existsSync("tsconfig.app.json") ? "tsconfig.app.json" : "tsconfig.json" },
    enhancedResolveOptions: { extensions: [".ts", ".tsx", ".js", ".jsx"] },
  },
};
