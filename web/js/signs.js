const finger = (name, octave, shift, open, text) => ({ name, octave, shift, open, text, hand: "left" });

export const SIGNS = [
  { name: "open", open: [1, 1, 1, 1, 1], text: "Open hand", hand: "right" },
  { name: "fist", open: [0, 0, 0, 0, 0], text: "Fist", hand: "right" },
  { name: "pinch", pinch: true, open: [0, 0, 1, 1, 1], text: "Thumb touches index finger", hand: "right" },
  finger("one", 3, 0, [0, 1, 0, 0, 0], "Index finger"),
  finger("two", 4, 0, [0, 1, 1, 0, 0], "Index and middle finger"),
  finger("three", 5, 0, [0, 1, 1, 1, 0], "Three fingers"),
  finger("one-sharp", 3, 1, [0, 1, 0, 0, 1], "Index and little finger"),
  finger("two-sharp", 4, 1, [0, 1, 1, 0, 1], "Index, middle and little finger"),
  finger("three-sharp", 5, 1, [0, 1, 1, 1, 1], "Four fingers, thumb closed"),
  finger("one-flat", 3, -1, [1, 1, 0, 0, 0], "Thumb and index finger"),
  finger("two-flat", 4, -1, [1, 1, 1, 0, 0], "Thumb, index and middle finger"),
  finger("three-flat", 5, -1, [1, 1, 1, 1, 0], "Thumb and three fingers")
];

export const signNamed = name => SIGNS.find(sign => sign.name === name);
