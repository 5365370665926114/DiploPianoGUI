declare module "luaparse" {
  const luaparse: {
    parse(input: string, options?: Record<string, unknown>): unknown;
  };
  export default luaparse;
}
