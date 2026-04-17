# TamtoWon
App allowing you to scan chosen directories for duplicate files and remove them.
Just a simple GTK app made in Nim lang.

> **Warning!** It's not production ready, might contain bugs!

## Features
* Fast scanning algorithm
* Preview multimedia file duplicates
* Advanced system for automatic marking duplicates for removal
  * various criteria available, e.g. location, name, date based and more

For example you can pick a directory on your PC's drive and some USB drive, then search for duplicates and add criteria to auto-remove only from that drive specifically. Or you can whitelist files based on any other criteria.

## Building

### Requirements
* [Nim compiler suite](https://nim-lang.org)
* [Owlkettle lib](https://github.com/can-lehmann/owlkettle)
* [GTK 4 dependencies](https://can-lehmann.github.io/owlkettle/docs/installation.html)

### Building

Build and run the debug version (slow but safe - doesn't delete files):
```
nim c -r ./src/main.nim 
```

Build and run the release version (much faster and allows deleting files):
```
nim c -d:release -r ./src/main.nim 
```

## Contributing
Issues and pull requests are welcome.

## License

GNU GPL v2
