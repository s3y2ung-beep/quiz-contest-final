import type { NextConfig } from "next";

// 모든 화면이 로그인 세션(쿠키)과 DB 시각에 따라 달라지므로 캐시 컴포넌트와 부분 사전 렌더링은 쓰지 않음.
const nextConfig: NextConfig = {};

export default nextConfig;
