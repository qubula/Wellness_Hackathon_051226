import React from "react";
import type { JSX } from "react";

// ---------------------------------------------------------------------------
// Dark+ palette (VS Code "Dark+ (default dark)" on macOS, custom title bar).
// Values verified against extensions/theme-defaults (dark_vs/dark_plus) in
// microsoft/vscode and code.visualstudio.com reference screenshots (ref/vscode/).
// ---------------------------------------------------------------------------
export const VS_DARK_PLUS: Record<string, string> = {
  // Workbench
  titleBar: "#3c3c3c",
  titleBarText: "#cccccc",
  activityBarBg: "#333333",
  activityBarFg: "#858585",
  activityBarActiveFg: "#ffffff",
  sideBarBg: "#252526",
  sideBarHeader: "#bbbbbb",
  treeFg: "#bbbbbb",
  treeSelectedBg: "#04395e",
  treeSelectedFg: "#ffffff",
  tabBarBg: "#252526",
  tabActiveBg: "#1e1e1e",
  tabInactiveBg: "#2d2d2d",
  tabActiveFg: "#ffffff",
  tabInactiveFg: "#969696",
  tabAccent: "#007acc",
  statusBarBg: "#007acc",
  statusBarFg: "#ffffff",
  // Editor
  editorBg: "#1e1e1e",
  editorFg: "#d4d4d4",
  lineNumber: "#858585",
  lineNumberActive: "#c6c6c6",
  lineHighlight: "#2a2d2e",
  cursor: "#aeafad",
  selection: "#264f78",
  scrollbar: "#424242",
  // Syntax (Dark+ tokenColors)
  keyword: "#569cd6",
  string: "#ce9178",
  comment: "#6a9955",
  function: "#dcdcaa",
  type: "#4ec9b0",
  variable: "#9cdcfe",
  number: "#b5cea8",
  punctuation: "#d4d4d4",
  // macOS traffic lights
  trafficRed: "#ff5f57",
  trafficYellow: "#febc2e",
  trafficGreen: "#28c840",
};

export type VSCTab = { name: string; active?: boolean; dirty?: boolean };
export type VSTreeNode = {
  name: string;
  kind: "file" | "dir";
  children?: VSTreeNode[];
  open?: boolean;
  active?: boolean;
};

// Layout constants (1:1 with VS Code on macOS, custom title bar).
export const TITLE_H = 30;
export const ACTIVITY_W = 48;
export const SIDEBAR_W = 250;
export const TAB_H = 35;
export const STATUS_H = 22;
export const ROW_H = 22;

const UI_FONT = "-apple-system, 'Helvetica Neue', Arial, sans-serif";

// ---------------------------------------------------------------------------
// Inline codicon SVGs (paths from microsoft/vscode-icons, icons/dark/*.svg —
// saved in ref/vscode/icons/). fill="currentColor" so CSS sets the tint.
// ---------------------------------------------------------------------------
function Icon(props: { d: string | string[]; size: number; color?: string; viewBox?: string }) {
  const paths = Array.isArray(props.d) ? props.d : [props.d];
  return (
    <svg
      width={props.size}
      height={props.size}
      viewBox={props.viewBox ?? "0 0 16 16"}
      style={{ display: "block", color: props.color }}
      fill="currentColor"
    >
      {paths.map((d, i) => (
        <path key={i} fillRule="evenodd" clipRule="evenodd" d={d} />
      ))}
    </svg>
  );
}

// Activity bar (viewBox 0 0 24 24 in the source set).
const ICONS_24 = "0 0 24 24";
const FILES_D =
  "M17.5 0H8.5L7 1.5V6H2.5L1 7.5V22.5699L2.5 24H14.5699L16 22.5699V18H20.7L22 16.5699V4.5L17.5 0ZM17.5 2.12L19.88 4.5H17.5V2.12ZM14.5 22.5H2.5V7.5H7V16.5699L8.5 18H14.5V22.5ZM20.5 16.5H8.5V1.5H16V6H20.5V16.5Z";
const SEARCH_D =
  "M15.25 1.02546e-06C13.6605 -0.000791296 12.1046 0.457574 10.7694 1.32007C9.43422 2.18256 8.37657 3.4124 7.72375 4.8617C7.07094 6.31099 6.85077 7.91801 7.0896 9.4895C7.32843 11.061 8.01604 12.5301 9.06995 13.72L1 22.88L2.12 23.88L10.17 14.76C11.2055 15.5693 12.4192 16.1196 13.7103 16.365C15.0014 16.6104 16.3325 16.5437 17.5927 16.1707C18.8528 15.7976 20.0055 15.1288 20.955 14.2201C21.9044 13.3114 22.623 12.1891 23.0509 10.9465C23.4789 9.70396 23.6038 8.37703 23.4153 7.07642C23.2267 5.77581 22.7302 4.53915 21.967 3.46924C21.2039 2.39933 20.1962 1.52711 19.0278 0.925416C17.8595 0.323719 16.5642 0.00991516 15.25 0.0100108V1.02546e-06ZM15.25 15C13.915 15 12.6099 14.6041 11.4999 13.8624C10.3898 13.1207 9.52469 12.0665 9.01379 10.8331C8.5029 9.59973 8.36919 8.24248 8.62964 6.93311C8.89009 5.62373 9.53305 4.42106 10.4771 3.47705C11.4211 2.53305 12.6237 1.89009 13.9331 1.62964C15.2425 1.36919 16.5997 1.5029 17.8331 2.01379C19.0665 2.52469 20.1207 3.38985 20.8624 4.49988C21.6041 5.60991 22 6.91498 22 8.25C22 10.0402 21.2888 11.7571 20.0229 13.023C18.7571 14.2888 17.0402 15 15.25 15Z";
const SOURCE_CONTROL_D =
  "M21.0067 8.22168C21.0102 7.52792 20.8205 6.84689 20.4589 6.25485C20.0971 5.66281 19.5778 5.18315 18.959 4.86957C18.3401 4.556 17.6461 4.42091 16.9548 4.47941C16.2635 4.53793 15.6022 4.78773 15.0448 5.20085C14.4875 5.61397 14.0561 6.17409 13.7991 6.8185C13.5421 7.4629 13.4695 8.16613 13.5895 8.84944C13.7096 9.53274 14.0174 10.1692 14.4787 10.6874C14.94 11.2056 15.5365 11.5852 16.2012 11.7836C15.9558 12.2824 15.576 12.703 15.1047 12.9979C14.6334 13.2929 14.0892 13.4505 13.5331 13.4532H10.5437C9.43702 13.4571 8.37138 13.8727 7.55427 14.6191V7.39809C8.46159 7.21288 9.26783 6.69737 9.81668 5.95151C10.3655 5.20565 10.6178 4.28256 10.5248 3.36121C10.4317 2.43987 9.99985 1.5859 9.31292 0.964873C8.62599 0.343845 7.73295 0 6.80691 0C5.88087 0 4.98783 0.343845 4.3009 0.964873C3.61397 1.5859 3.18211 2.43987 3.08904 3.36121C2.99596 4.28256 3.24831 5.20565 3.79715 5.95151C4.34599 6.69737 5.15223 7.21288 6.05955 7.39809V16.5159C5.15393 16.6891 4.34299 17.1877 3.77969 17.9176C3.21639 18.6476 2.93968 19.5585 3.00173 20.4785C3.06379 21.3984 3.46033 22.2639 4.11656 22.9115C4.77279 23.5592 5.64335 23.9444 6.56403 23.9944C7.48472 24.0445 8.39187 23.7558 9.1144 23.183C9.83693 22.6102 10.3249 21.7928 10.4862 20.885C10.6475 19.9771 10.4712 19.0417 9.99023 18.255C9.50932 17.4683 8.75717 16.8848 7.87564 16.6145C8.12152 16.1162 8.50142 15.6963 8.97272 15.4019C9.44401 15.1074 9.98803 14.9503 10.5437 14.9479H13.5331C14.4658 14.9436 15.3739 14.6486 16.1311 14.1039C16.8882 13.5592 17.4566 12.792 17.7572 11.9091C18.6531 11.7914 19.476 11.3528 20.0735 10.6748C20.671 9.9968 21.0025 9.12533 21.0067 8.22168ZM4.56483 3.73752C4.56483 3.29408 4.69633 2.8606 4.94269 2.4919C5.18906 2.12319 5.53922 1.83581 5.9489 1.66611C6.3586 1.49642 6.8094 1.45202 7.24432 1.53854C7.67924 1.62504 8.07874 1.83857 8.3923 2.15214C8.70586 2.4657 8.9194 2.8652 9.00591 3.30012C9.09241 3.73504 9.04802 4.18585 8.87832 4.59553C8.70862 5.00521 8.42125 5.35539 8.05254 5.60175C7.68383 5.84811 7.25035 5.9796 6.80691 5.9796C6.21227 5.9796 5.642 5.74339 5.22152 5.32291C4.80105 4.90245 4.56483 4.33216 4.56483 3.73752ZM9.04899 20.1794C9.04899 20.6229 8.91749 21.0563 8.67113 21.425C8.42476 21.7937 8.0746 22.0811 7.66492 22.2508C7.25523 22.4205 6.80442 22.4649 6.36951 22.3784C5.93458 22.292 5.53509 22.0784 5.22152 21.7648C4.90796 21.4512 4.69443 21.0517 4.60791 20.6169C4.52141 20.1819 4.5658 19.7311 4.7355 19.3214C4.9052 18.9117 5.19258 18.5615 5.56128 18.3152C5.92999 18.0689 6.36347 17.9373 6.80691 17.9373C7.40155 17.9373 7.97183 18.1736 8.3923 18.594C8.81277 19.0145 9.04899 19.5848 9.04899 20.1794ZM17.2699 10.4638C16.8265 10.4638 16.393 10.3322 16.0243 10.0859C15.6556 9.83954 15.3683 9.48937 15.1986 9.07969C15.0289 8.67 14.9844 8.2192 15.0709 7.78427C15.1574 7.34935 15.3709 6.94985 15.6845 6.63629C15.9981 6.32273 16.3976 6.10919 16.8325 6.02268C17.2674 5.93617 17.7183 5.98058 18.1279 6.15027C18.5377 6.31997 18.8878 6.60734 19.1341 6.97605C19.3805 7.34476 19.512 7.77823 19.512 8.22168C19.512 8.81632 19.2757 9.3866 18.8553 9.80706C18.4348 10.2275 17.8645 10.4638 17.2699 10.4638Z";
const RUN_D =
  "M10.94 13.5L9.62 14.82C9.41924 14.0117 8.95376 13.2939 8.29772 12.7809C7.64168 12.2679 6.83282 11.9892 6 11.9892C5.16718 11.9892 4.35832 12.2679 3.70228 12.7809C3.04624 13.2939 2.58076 14.0117 2.38 14.82L1.06 13.5L0 14.56L1.72 16.28L1.5 16.5V18H0V19.5H1.5V19.58C1.5765 20.0687 1.71425 20.5458 1.91 21L0 22.94L1.06 24L2.71 22.35C3.10257 22.8509 3.60118 23.2586 4.17002 23.5438C4.73885 23.8291 5.36381 23.9849 6 24C6.63619 23.9849 7.26115 23.8291 7.82998 23.5438C8.39882 23.2586 8.89743 22.8509 9.29 22.35L10.94 24L12 22.94L10.09 21C10.2882 20.5362 10.426 20.0489 10.5 19.55V19.45H12V18H10.5V16.5L10.28 16.28L12 14.56L10.94 13.5ZM6 13.5C6.59674 13.5 7.16903 13.7371 7.59099 14.159C8.01295 14.581 8.25 15.1533 8.25 15.75H3.75C3.75 15.1533 3.98705 14.581 4.40901 14.159C4.83097 13.7371 5.40326 13.5 6 13.5V13.5ZM9 19.5C8.92674 20.2709 8.58713 20.9921 8.0396 21.5396C7.49207 22.0871 6.77085 22.4267 6 22.5C5.22915 22.4267 4.50793 22.0871 3.9604 21.5396C3.41287 20.9921 3.07326 20.2709 3 19.5V17.25H9V19.5ZM23.76 9.6V10.86L13.5 17.37V15.6L22 10.23L9 2V11.46C8.54306 11.139 8.03624 10.8958 7.5 10.74V0.63L8.64 0L23.76 9.6Z";
const EXTENSIONS_D =
  "M13.5 1.5L15 0H22.5L24 1.5V9L22.5 10.5H15L13.5 9V1.5ZM15 1.5V9H22.5V1.5H15ZM0 15V6L1.5 4.5H9L10.5 6V13.5H18L19.5 15V22.5L18 24H10.5H9H1.5L0 22.5V15ZM9 13.5V6H1.5V13.5H9ZM9 15H1.5V22.5H9V15ZM10.5 22.5H18V15H10.5V22.5Z";

// Small 16px icons (status bar, tree, tabs).
const SYNC_D =
  "M2.00583 8.26691L0.78 9.50003L0 8.73003L2.09 6.66003L2.85 6.67003L4.94 8.79003L4.18 9.55003L3.01348 8.36995C3.2028 10.9586 5.363 13 8 13C9.91062 13 11.571 11.9283 12.4127 10.3533L13.226 10.9499C12.1959 12.7709 10.2415 14 8 14C4.77573 14 2.14547 11.4568 2.00583 8.26691ZM12.9961 7.80051L11.76 6.55005L11 7.31005L13.09 9.42005L13.85 9.43005L15.94 7.36005L15.19 6.60005L13.996 7.78004C13.8803 4.56823 11.2401 2 8 2C5.83727 2 3.94179 3.14427 2.88597 4.86043L3.69563 5.45436C4.56647 3.98506 6.1682 3 8 3C10.6946 3 12.8914 5.13157 12.9961 7.80051Z";
const ERROR_D =
  "M8.59975 0.999985C10.1998 1.09999 11.6998 1.89999 12.7998 2.99999C14.0998 4.39999 14.7998 6.09999 14.7998 8.09999C14.7998 9.69999 14.1998 11.2 13.1998 12.5C12.1998 13.7 10.7998 14.6 9.19975 14.9C7.59975 15.2 5.99975 15 4.59975 14.2C3.19975 13.4 2.09975 12.2 1.49975 10.7C0.899753 9.19999 0.799753 7.49999 1.29975 5.99999C1.79975 4.39999 2.69975 3.09999 4.09975 2.19999C5.39975 1.29999 6.99975 0.899985 8.59975 0.999985ZM9.09975 13.9C10.3998 13.6 11.5998 12.9 12.4998 11.8C13.2998 10.7 13.7998 9.39999 13.6998 7.99999C13.6998 6.39999 13.0998 4.79999 11.9998 3.69999C10.9998 2.69999 9.79975 2.09999 8.39975 1.99999C7.09975 1.89999 5.69975 2.19999 4.59975 2.99999C3.49975 3.79999 2.69975 4.89999 2.29975 6.29999C1.89975 7.59999 1.89975 8.99999 2.49975 10.3C3.09975 11.6 3.99975 12.6 5.19975 13.3C6.39975 14 7.79975 14.2 9.09975 13.9ZM7.89974 7.5L10.2997 5L10.9997 5.7L8.59974 8.2L10.9997 10.7L10.2997 11.4L7.89974 8.9L5.49974 11.4L4.79974 10.7L7.19974 8.2L4.79974 5.7L5.49974 5L7.89974 7.5Z";
const WARNING_D =
  "M7.55976 1H8.43976L14.9798 13.26L14.5398 14H1.43976L0.999756 13.26L7.55976 1ZM7.99976 2.28L2.27976 13H13.6998L7.99976 2.28ZM8.62476 12V11H7.37476V12H8.62476ZM7.37476 10V6H8.62476V10H7.37476Z";
const BELL_D =
  "M13.3772 10.5735C13.126 9.80788 12.9944 9.00633 12.9944 8.19282V6.19493C13.0063 4.92681 12.5637 3.69457 11.7263 2.74946C10.8888 1.79239 9.74033 1.18226 8.48417 1.02673C7.79029 0.954953 7.08445 1.02673 6.4145 1.25404C5.74455 1.46938 5.13441 1.82828 4.61999 2.30682C4.10556 2.77339 3.68684 3.34764 3.41168 3.9817C3.13652 4.61576 2.981 5.29767 2.981 6.00351V8.20478C2.981 9.00633 2.8494 9.80788 2.59817 10.5735L2 12.3441L2.47854 13.0021H5.98382C5.98382 13.5285 6.19916 14.0429 6.57002 14.4138C6.94089 14.7847 7.45532 15 7.98171 15C8.5081 15 9.02252 14.7847 9.39339 14.4138C9.76425 14.0429 9.9796 13.5285 9.9796 13.0021H13.4849L13.9634 12.3441L13.3772 10.5735ZM8.68755 13.7199C8.49613 13.9113 8.2449 14.019 7.98171 14.019C7.71851 14.019 7.46728 13.9113 7.27586 13.7199C7.08445 13.5285 6.97678 13.2773 6.97678 13.0141H8.97467C8.98663 13.2773 8.87896 13.5285 8.68755 13.7199ZM3.17241 12.0091L3.54328 10.8965C3.8304 10.0232 3.98593 9.114 3.98593 8.20478V6.00351C3.98593 5.44123 4.10556 4.89092 4.33287 4.38845C4.56017 3.87403 4.88318 3.41942 5.3019 3.04855C5.72062 2.66572 6.21112 2.3786 6.73751 2.21111C7.27586 2.03166 7.83815 1.97184 8.38846 2.03166C9.39339 2.16326 10.3265 2.66572 10.9845 3.43138C11.6545 4.19704 12.0014 5.19 11.9894 6.20689V8.21675C11.9894 9.12596 12.133 10.0352 12.4321 10.9085L12.803 12.0211H3.17241V12.0091Z";
const CHEVRON_DOWN_D =
  "M7.97612 10.0719L12.3334 5.7146L12.9521 6.33332L8.28548 11L7.66676 11L3.0001 6.33332L3.61882 5.7146L7.97612 10.0719Z";
const CHEVRON_RIGHT_D =
  "M10.0719 8.02397L5.7146 3.66666L6.33332 3.04794L11 7.71461V8.33333L6.33332 13L5.7146 12.3813L10.0719 8.02397Z";
const FILE_D =
  "M10.57 1.14L13.85 4.44L14 4.8V14.5L13.5 15H2.5L2 14.5V1.5L2.5 1H10.22L10.57 1.14ZM10 5H13L10 2V5ZM3 2V14H13V6H9.5L9 5.5V2H3ZM11 7H5V8H11V7ZM5 9H11V10H5V9ZM11 11H5V12H11V11Z";
const FOLDER_D =
  "M14.5 3H7.70996L6.85999 2.15002L6.51001 2H1.51001L1.01001 2.5V6.5V13.5L1.51001 14H14.51L15.01 13.5V9V3.5L14.5 3ZM13.99 11.49V13H1.98999V11.49V7.48999V7H6.47998L6.82996 6.84998L7.68994 5.98999H14V7.48999L13.99 11.49ZM13.99 5H7.48999L7.14001 5.15002L6.28003 6.01001H2V3.01001H6.29004L7.14001 3.85999L7.5 4.01001H14L13.99 5Z";
const CLOSE_D =
  "M8.00004 8.70711L11.6465 12.3536L12.3536 11.6465L8.70714 8.00001L12.3536 4.35356L11.6465 3.64645L8.00004 7.2929L4.35359 3.64645L3.64648 4.35356L7.29293 8.00001L3.64648 11.6465L4.35359 12.3536L8.00004 8.70711Z";

// File icon colour per extension (Seti-ish tints used by Dark+).
function fileColor(name: string): string {
  if (name.endsWith(".swift")) return "#f05138";
  if (name.endsWith(".md")) return "#519aba";
  if (name.endsWith(".json")) return "#cbcb41";
  if (name.endsWith(".ts") || name.endsWith(".tsx")) return "#519aba";
  if (name.endsWith(".png") || name.endsWith(".svg")) return "#a074c4";
  return "#c5c5c5";
}

function TrafficLights() {
  const light = (color: string) => (
    <div
      key={color}
      style={{
        width: 12,
        height: 12,
        borderRadius: 6,
        background: color,
        boxShadow: "inset 0 0 0 0.5px rgba(0,0,0,0.2)",
      }}
    />
  );
  return (
    <div style={{ position: "absolute", left: 12, top: 9, display: "flex", gap: 8 }}>
      {light(VS_DARK_PLUS.trafficRed)}
      {light(VS_DARK_PLUS.trafficYellow)}
      {light(VS_DARK_PLUS.trafficGreen)}
    </div>
  );
}

function TitleBar(props: { title: string }) {
  return (
    <div
      style={{
        height: TITLE_H,
        flexShrink: 0,
        background: VS_DARK_PLUS.titleBar,
        position: "relative",
        borderBottom: "1px solid #2b2b2b",
      }}
    >
      <TrafficLights />
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          top: 0,
          height: TITLE_H,
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          fontSize: 13,
          color: VS_DARK_PLUS.titleBarText,
          fontFamily: UI_FONT,
          pointerEvents: "none",
          whiteSpace: "nowrap",
          overflow: "hidden",
        }}
      >
        {props.title}
      </div>
    </div>
  );
}

function ActivityBar() {
  const items = [
    { d: FILES_D, active: true },
    { d: SEARCH_D, active: false },
    { d: SOURCE_CONTROL_D, active: false },
    { d: RUN_D, active: false },
    { d: EXTENSIONS_D, active: false },
  ];
  return (
    <div
      style={{
        width: ACTIVITY_W,
        flexShrink: 0,
        background: VS_DARK_PLUS.activityBarBg,
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
      }}
    >
      {items.map((it, i) => (
        <div
          key={i}
          style={{
            width: ACTIVITY_W,
            height: ACTIVITY_W,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            color: it.active ? VS_DARK_PLUS.activityBarActiveFg : VS_DARK_PLUS.activityBarFg,
          }}
        >
          <Icon d={it.d} size={24} viewBox={ICONS_24} />
        </div>
      ))}
    </div>
  );
}

function TreeRow(props: { node: VSTreeNode; depth: number }) {
  const { node, depth } = props;
  const selected = !!node.active;
  return (
    <div
      style={{
        height: ROW_H,
        display: "flex",
        alignItems: "center",
        paddingLeft: 8 + depth * 8,
        paddingRight: 8,
        background: selected ? VS_DARK_PLUS.treeSelectedBg : "transparent",
        color: selected ? VS_DARK_PLUS.treeSelectedFg : VS_DARK_PLUS.treeFg,
        fontSize: 13,
        fontFamily: UI_FONT,
        whiteSpace: "nowrap",
        overflow: "hidden",
        cursor: "default",
      }}
    >
      {node.kind === "dir" ? (
        <>
          <span style={{ display: "flex", width: 16, justifyContent: "center", flexShrink: 0 }}>
            <Icon d={node.open ? CHEVRON_DOWN_D : CHEVRON_RIGHT_D} size={16} color={selected ? "#ffffff" : "#c5c5c5"} />
          </span>
          <span style={{ display: "flex", marginRight: 6, flexShrink: 0 }}>
            <Icon d={FOLDER_D} size={16} color={selected ? "#ffffff" : "#a8a8a8"} />
          </span>
          <span style={{ overflow: "hidden", textOverflow: "ellipsis" }}>
            {depth === 0 ? node.name.toUpperCase() : node.name}
          </span>
        </>
      ) : (
        <>
          <span style={{ width: 16, flexShrink: 0 }} />
          <span style={{ display: "flex", marginRight: 6, flexShrink: 0 }}>
            <Icon d={FILE_D} size={16} color={fileColor(node.name)} />
          </span>
          <span style={{ overflow: "hidden", textOverflow: "ellipsis" }}>{node.name}</span>
        </>
      )}
    </div>
  );
}

function TreeRows(props: { nodes: VSTreeNode[]; depth: number }) {
  return (
    <>
      {props.nodes.map((n) => (
        <React.Fragment key={n.name}>
          <TreeRow node={n} depth={props.depth} />
          {n.kind === "dir" && n.open && n.children ? (
            <TreeRows nodes={n.children} depth={props.depth + 1} />
          ) : null}
        </React.Fragment>
      ))}
    </>
  );
}

function SideBar(props: { tree: VSTreeNode[] }) {
  return (
    <div
      style={{
        width: SIDEBAR_W,
        flexShrink: 0,
        background: VS_DARK_PLUS.sideBarBg,
        borderRight: "1px solid #1b1b1b",
        display: "flex",
        flexDirection: "column",
        overflow: "hidden",
      }}
    >
      <div
        style={{
          height: 36,
          flexShrink: 0,
          display: "flex",
          alignItems: "center",
          paddingLeft: 20,
          fontSize: 11,
          letterSpacing: 0.5,
          color: VS_DARK_PLUS.sideBarHeader,
          fontFamily: UI_FONT,
        }}
      >
        EXPLORER
      </div>
      <div style={{ flex: 1, overflow: "hidden" }}>
        <TreeRows nodes={props.tree} depth={0} />
      </div>
    </div>
  );
}

function TabBar(props: { tabs: VSCTab[] }) {
  return (
    <div
      style={{
        height: TAB_H,
        flexShrink: 0,
        background: VS_DARK_PLUS.tabBarBg,
        display: "flex",
        alignItems: "flex-end",
        overflow: "hidden",
      }}
    >
      {props.tabs.map((t) => {
        const active = !!t.active;
        return (
          <div
            key={t.name}
            style={{
              height: TAB_H,
              minWidth: 120,
              maxWidth: 220,
              padding: "0 10px",
              display: "flex",
              alignItems: "center",
              gap: 7,
              background: active ? VS_DARK_PLUS.tabActiveBg : VS_DARK_PLUS.tabInactiveBg,
              color: active ? VS_DARK_PLUS.tabActiveFg : VS_DARK_PLUS.tabInactiveFg,
              borderRight: "1px solid " + VS_DARK_PLUS.tabBarBg,
              borderTop: active ? "1px solid " + VS_DARK_PLUS.tabAccent : "1px solid transparent",
              fontSize: 13,
              fontFamily: UI_FONT,
              whiteSpace: "nowrap",
              overflow: "hidden",
              boxSizing: "border-box",
            }}
          >
            <span style={{ display: "flex", flexShrink: 0 }}>
              <Icon d={FILE_D} size={16} color={fileColor(t.name)} />
            </span>
            <span style={{ overflow: "hidden", textOverflow: "ellipsis" }}>{t.name}</span>
            {t.dirty ? (
              <span
                style={{
                  width: 7,
                  height: 7,
                  borderRadius: 4,
                  background: VS_DARK_PLUS.tabActiveFg,
                  flexShrink: 0,
                  marginLeft: 2,
                }}
              />
            ) : active ? (
              <span style={{ display: "flex", flexShrink: 0, marginLeft: 2, opacity: 0.8 }}>
                <Icon d={CLOSE_D} size={14} color={VS_DARK_PLUS.tabActiveFg} />
              </span>
            ) : null}
          </div>
        );
      })}
    </div>
  );
}

function StatusBar() {
  const item: React.CSSProperties = {
    display: "flex",
    alignItems: "center",
    gap: 4,
    whiteSpace: "nowrap",
  };
  return (
    <div
      style={{
        height: STATUS_H,
        flexShrink: 0,
        background: VS_DARK_PLUS.statusBarBg,
        color: VS_DARK_PLUS.statusBarFg,
        display: "flex",
        alignItems: "center",
        justifyContent: "space-between",
        padding: "0 12px",
        fontSize: 12,
        fontFamily: UI_FONT,
      }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
        <span style={item}>
          <Icon d={SOURCE_CONTROL_D} size={14} viewBox={ICONS_24} color="#ffffff" />
          main
        </span>
        <span style={item}>
          <Icon d={SYNC_D} size={14} color="#ffffff" />
        </span>
        <span style={item}>
          <Icon d={ERROR_D} size={14} color="#ffffff" />0
        </span>
        <span style={item}>
          <Icon d={WARNING_D} size={14} color="#ffffff" />0
        </span>
      </div>
      <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
        <span style={item}>Swift</span>
        <span style={item}>Ln 12, Col 4</span>
        <span style={item}>Spaces: 4</span>
        <span style={item}>UTF-8</span>
        <span style={item}>LF</span>
        <span style={item}>
          <Icon d={BELL_D} size={14} color="#ffffff" />
        </span>
      </div>
    </div>
  );
}

// ---------------------------------------------------------------------------
// The window itself. `children` render in the editor area under the tab bar.
// ---------------------------------------------------------------------------
export function VSCodeWindow(props: {
  title?: string;
  tree: VSTreeNode[];
  tabs: VSCTab[];
  children?: React.ReactNode;
  style?: React.CSSProperties;
}): JSX.Element {
  return (
    <div
      style={{
        width: "100%",
        height: "100%",
        display: "flex",
        flexDirection: "column",
        background: VS_DARK_PLUS.editorBg,
        overflow: "hidden",
        userSelect: "none",
        ...props.style,
      }}
    >
      <TitleBar title={props.title ?? "Visual Studio Code"} />
      <div style={{ flex: 1, display: "flex", minHeight: 0 }}>
        <ActivityBar />
        <SideBar tree={props.tree} />
        <div style={{ flex: 1, display: "flex", flexDirection: "column", minWidth: 0 }}>
          <TabBar tabs={props.tabs} />
          <div
            style={{
              flex: 1,
              position: "relative",
              background: VS_DARK_PLUS.editorBg,
              overflow: "hidden",
              minHeight: 0,
            }}
          >
            {props.children}
          </div>
        </div>
      </div>
      <StatusBar />
    </div>
  );
}
