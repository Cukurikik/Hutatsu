'use strict';
const { handleMfa } = require('./_lib');
module.exports = (req, res) => handleMfa(req, res);
