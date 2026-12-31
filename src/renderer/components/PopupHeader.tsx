// Native traffic lights keep their pixel positions when text size changes.
export const PopupHeader = ({ title }: { title: string }) => (
  <header
    className="flex shrink-0 items-center justify-center window-drag"
    style={{ height: 40, paddingInline: 96 }}
  >
    <h1 className="truncate heading-4" title={title}>
      {title}
    </h1>
  </header>
);
