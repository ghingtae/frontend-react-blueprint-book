import { decodePath, pageSlug } from "@/handbook/domain/page";

const BASE = import.meta.env.BASE_URL.replace(/\/$/, "");

export const homePath = () => `${BASE}/`;
export const pagePath = (slug: string, hash = "") => `${BASE}/read/${slug}${hash ? `#${hash}` : ""}`;
export const figurePath = (name: string) => `${BASE}/figures/${name}`;

/** 차례에 없는 글은 원본을 연다. */
export const sourcePath = (slug: string, hash = "") =>
  `https://github.com/ghingtae/tool-rust-blueprint-bcode/blob/main/Docs/${slug.split("/").map(encodeURIComponent).join("/")}.md${hash ? `#${hash}` : ""}`;

/** 주소에서 읽을 글을 찾는다. 첫 화면이면 null 이다. /read/ 밖의 모르는 주소는 없는 글이다. */
export function slugFromPath(pathname: string): string | null {
  const path = pathname.slice(BASE.length).replace(/\/$/, "").replace(/\.html$/, "");
  if (path === "" || path === "/index") return null;
  return path.startsWith("/read/") ? pageSlug(decodePath(path.slice("/read/".length))) : "";
}
