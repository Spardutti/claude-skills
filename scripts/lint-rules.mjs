const isTest = (f) => /\.(test|spec)\.|(^|\/)(test|tests|__tests__)\//.test(f);
const isCode = (f) => /\.(m?js|jsx|ts|tsx)$/.test(f) && !isTest(f);

// A test's describe() callback is one long function by design, and React
// components are left unannotated by convention, so each rule names its files.
export const RULES = [
  {
    id: "max-lines-per-function",
    skills: ["code-structure"],
    config: ["error", { max: 30, skipBlankLines: true, skipComments: true }],
    applies: isCode,
  },
  {
    id: "@typescript-eslint/explicit-module-boundary-types",
    skills: ["code-structure"],
    config: "error",
    applies: (f) => /\.ts$/.test(f) && !isTest(f),
  },
  { id: "max-params", skills: ["code-structure"], config: ["error", { max: 4 }], applies: isCode },
  { id: "max-depth", skills: ["code-structure"], config: ["error", { max: 3 }], applies: isCode },
  { id: "complexity", skills: ["code-structure"], config: ["error", { max: 10 }], applies: isCode },
  { id: "no-alert", skills: ["frontend"], config: "error", applies: isCode },
  { id: "no-console", skills: ["frontend", "backend"], config: "error", applies: isCode },
  {
    id: "no-restricted-imports",
    skills: ["frontend"],
    config: ["error", { patterns: [{ group: ["@radix-ui/*", "radix-ui"], message: "Build on Base UI through components/ui/." }] }],
    applies: isCode,
  },
];
