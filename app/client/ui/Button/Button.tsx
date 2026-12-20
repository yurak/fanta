import cn from "classnames";
import styles from "./Button.module.scss";

// Either a button that does something or a link that goes somewhere, told apart by which prop is
// given — the same shape `ui/Link` uses for the mirror case. Navigation rendered as a <button> with
// an onClick that sets location costs the middle click, "open in new tab" and the URL on hover, so
// an action that is really a link gets an <a> and keeps them.
const Button = ({
  variant = "primary",
  size = "medium",
  block,
  disabled,
  children,
  ...props
}: {
  variant?: "primary" | "secondary",
  size?: "small" | "medium" | "large",
  block?: boolean,
  disabled?: boolean,
  children: React.ReactNode,
} & (
  | { href: string, onClick?: never }
  | { href?: never, onClick: () => void }
)) => {
  const className = cn(styles.button, {
    [styles.secondary]: variant === "secondary",
    [styles.small]: size === "small",
    [styles.large]: size === "large",
    [styles.disabled]: disabled,
    [styles.block]: block,
  });

  if (props.href) {
    return (
      <a className={cn(className, styles.asLink)} href={props.href}>
        {children}
      </a>
    );
  }

  return (
    <button className={className} disabled={disabled} onClick={props.onClick}>
      {children}
    </button>
  );
};

export default Button;
